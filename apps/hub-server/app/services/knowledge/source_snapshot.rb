require "fileutils"
require "tmpdir"

module Knowledge
  class SourceSnapshot
    MAX_TOTAL_BYTES = 64 * 1024 * 1024 * 1024

    def initialize(source_root:, revisions_root:, expected_digest:, capture_id:)
      @source_root = Pathname.new(source_root)
      @revisions_root = Pathname.new(revisions_root)
      @expected_digest = expected_digest
      @capture_id = capture_id
      raise Failure.new(:invalid_request) unless /\A[0-9a-f]{64}\z/.match?(expected_digest) &&
        /\A[0-9a-f-]{36}\z/.match?(capture_id)
    end

    def capture!
      safe_directory!(@revisions_root)
      FileTree.open(@source_root) do |source|
        @manifest_bytes = source.read("source.json", limit: FileTree::JSON_LIMIT)
        unless Digest::SHA256.hexdigest(@manifest_bytes) == @expected_digest
          raise Failure.new(:source_not_ready)
        end
        @manifest = Contracts.validate!("source", Contracts.parse(@manifest_bytes))
        validate_inventory!
        verify!(source, code: :source_not_ready)
        @stage = Pathname.new(Dir.mktmpdir(".capture-#{@capture_id}-", @revisions_root))
        File.open(@stage.join("source.json"), "wx", 0o600) do |file|
          file.binmode
          file.write(@manifest_bytes)
          file.fsync
        end
        copy_files(source)
        SourceContract.new(root: @stage, manifest: @manifest).validate!
        ActiveSupport::Notifications.instrument("knowledge.source_copied", capture_id: @capture_id)
        verify!(source, code: :source_changed)
        seal!
        publish!
        @manifest
      end
    rescue Errno::ENOSPC, Errno::EDQUOT, Errno::EFBIG
      raise Failure.new(:insufficient_storage)
    rescue Failure => error
      if error.code == "invalid_source" && !error.location
        raise Failure.new(error.code, location: { "file" => "source.json" })
      end
      raise
    ensure
      if @stage&.exist?
        FileUtils.chmod_R(0o700, @stage)
        FileUtils.remove_entry(@stage)
      end
    end

    private
      def validate_inventory!
        files = @manifest.fetch("files")
        paths = files.map { |entry| entry.fetch("path") }
        paths.each { |path| FileTree.validate_path!(path) }
        if paths.any? { |path| path.downcase == "source.json" } || paths.map(&:downcase).uniq.length != paths.length ||
            files.sum { |entry| entry.fetch("bytes") } > MAX_TOTAL_BYTES
          raise Failure.new(:invalid_source)
        end
        files.each do |entry|
          unless %w[asset document].include?(entry.fetch("kind")) || entry.fetch("bytes") <= FileTree::JSON_LIMIT
            raise Failure.new(:invalid_source)
          end
        end
      end

      def verify!(tree, code:)
        expected = [ "source.json", *@manifest.fetch("files").map { |entry| entry.fetch("path") } ].sort
        actual = tree.files
        unless actual == expected
          path = ((expected - actual) + (actual - expected)).first
          raise Failure.new(code, location: { "file" => path })
        end
        unless tree.read("source.json", limit: FileTree::JSON_LIMIT) == @manifest_bytes
          raise Failure.new(code, location: { "file" => "source.json" })
        end
        @manifest.fetch("files").each do |entry|
          actual = tree.transfer(entry.fetch("path"), limit: entry.fetch("bytes"))
          unless actual == entry.values_at("bytes", "sha256")
            raise Failure.new(code, location: { "file" => entry.fetch("path") })
          end
        end
      rescue Failure => error
        raise if %w[unsafe_path invalid_source].include?(error.code)
        raise Failure.new(code, location: error.location)
      end

      def copy_files(source)
        @manifest.fetch("files").each do |entry|
          destination = @stage.join(entry.fetch("path"))
          FileUtils.mkdir_p(destination.dirname, mode: 0o700)
          File.open(destination, "wx", 0o600) do |output|
            output.binmode
            actual = source.transfer(entry.fetch("path"), limit: entry.fetch("bytes"), output: output)
            raise Failure.new(:source_changed) unless actual == entry.values_at("bytes", "sha256")
            output.fsync
          end
        end
      end

      def seal!
        FileTree.open(@stage) do |tree|
          tree.files.each { |relative| File.chmod(0o444, @stage.join(relative)) }
        end
        directories = [ @stage, *Dir.glob(@stage.join("**/*")).select { |path| File.directory?(path) } ]
        directories.reverse_each do |path|
          File.chmod(0o555, path)
          File.open(path, File::RDONLY | File::NOFOLLOW, &:fsync)
        end
      end

      def publish!
        lock = @revisions_root.join(".publish.lock")
        File.open(lock, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |file|
          raise Failure.new(:unsafe_path) unless file.stat.file? && file.flock(File::LOCK_EX)
          destination = @revisions_root.join(@expected_digest)
          raise Failure.new(:unsafe_path) if destination.symlink?
          if destination.exist?
            FileTree.open(destination) { |tree| verify!(tree, code: :capture_failed) }
          else
            File.rename(@stage, destination)
            File.open(@revisions_root, File::RDONLY | File::NOFOLLOW, &:fsync)
          end
        end
      rescue Errno::ELOOP
        raise Failure.new(:unsafe_path)
      end

      def safe_directory!(path)
        unless path.absolute? && path.directory? && !path.symlink? && path.realpath == path
          raise Failure.new(:unsafe_path)
        end
      end
  end
end
