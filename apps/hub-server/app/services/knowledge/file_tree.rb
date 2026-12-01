require "digest"

module Knowledge
  class FileTree
    JSON_LIMIT = 32 * 1024 * 1024
    BLOCK_SIZE = 256 * 1024
    FLAGS = File::RDONLY | File::NOFOLLOW | File::NONBLOCK

    def self.open(root)
      tree = new(root)
      yield tree
    ensure
      tree&.close
    end

    def self.validate_path!(relative)
      components = relative.is_a?(String) ? relative.split("/", -1) : []
      unless relative.is_a?(String) && relative.bytesize <= 1024 && components.size.between?(1, 32) &&
          components.all? { |component| /\A[A-Za-z0-9][A-Za-z0-9._-]*\z/.match?(component) }
        raise Failure.new(:unsafe_path)
      end
    end

    def initialize(root)
      @path = Pathname.new(root).expand_path
      @root = File.open(@path, FLAGS)
      unless @root.stat.directory? && File.realpath(anchor(@root)) == @path.to_s
        raise Failure.new(:unsafe_path)
      end
    rescue Errno::ENOENT, Errno::ENOTDIR
      @root&.close
      raise Failure.new(:source_unavailable)
    rescue Errno::ELOOP, Errno::EACCES, Errno::EPERM
      @root&.close
      raise Failure.new(:unsafe_path)
    rescue StandardError
      @root&.close
      raise
    end

    def close
      @root.close unless @root.closed?
    end

    def files
      stat = File.lstat(@path)
      unless stat.directory? && [ stat.dev, stat.ino ] == [ @root.stat.dev, @root.stat.ino ]
        raise Failure.new(:source_changed)
      end
      entries = []
      walk(@root, [], entries)
      entries.sort
    rescue Errno::ENOENT
      raise Failure.new(:source_changed)
    end

    def read(relative, limit:)
      open_file(relative) do |file|
        before = signature(file)
        raise Failure.new(:invalid_source) if file.size > limit
        bytes = file.read(limit + 1)
        raise Failure.new(:source_changed) if bytes.bytesize > limit || before != signature(file)
        bytes
      end
    end

    def transfer(relative, limit:, output: nil, inspect: nil)
      open_file(relative) do |file|
        before = signature(file)
        inspect&.call(file)
        file.rewind
        bytes = 0
        digest = Digest::SHA256.new
        while (block = file.read([ BLOCK_SIZE, limit - bytes + 1 ].min))
          bytes += block.bytesize
          raise Failure.new(:source_changed) if bytes > limit
          yield if block_given?
          digest.update(block)
          output&.write(block)
        end
        raise Failure.new(:source_changed) unless before == signature(file)
        [ bytes, digest.hexdigest ]
      end
    end

    def each_line(relative, max_line_bytes:)
      open_file(relative) do |file|
        before = signature(file)
        while (line = file.gets(max_line_bytes + 1))
          raise Failure.new(:invalid_source) if line.bytesize > max_line_bytes || !line.end_with?("\n")
          yield line
        end
        raise Failure.new(:source_changed) unless before == signature(file)
      end
    end

    def replace_manifest(bytes)
      temporary = "#{anchor(@root)}/.source-#{SecureRandom.hex(16)}"
      File.open(temporary, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |file|
        file.write(bytes)
        file.fsync
      end
      File.rename(temporary, "#{anchor(@root)}/source.json")
      @root.fsync
    ensure
      File.unlink(temporary) if temporary && File.exist?(temporary)
    end

    private
      def anchor(file)
        "/proc/self/fd/#{file.fileno}"
      end

      def signature(file)
        stat = file.stat
        [ stat.dev, stat.ino, stat.size, stat.mtime, stat.ctime ]
      end

      def open_file(relative)
        self.class.validate_path!(relative)
        opened = []
        parent = @root
        parts = relative.split("/")
        parts.each_with_index do |component, index|
          file = File.open("#{anchor(parent)}/#{component}", FLAGS)
          opened << file
          expected = index == parts.length - 1 ? file.stat.file? : file.stat.directory?
          raise Failure.new(:unsafe_path) unless expected
          parent = file
        end
        yield parent.binmode
      rescue Errno::ENOENT, Errno::ENOTDIR
        raise Failure.new(:source_not_ready)
      rescue Errno::ELOOP, Errno::EACCES, Errno::EPERM
        raise Failure.new(:unsafe_path)
      ensure
        opened&.reverse_each(&:close)
      end

      def walk(directory, prefix, entries)
        Dir.children(anchor(directory)).sort.each do |name|
          parts = prefix + [ name ]
          relative = parts.join("/")
          self.class.validate_path!(relative)
          File.open("#{anchor(directory)}/#{name}", FLAGS) do |file|
            if file.stat.directory?
              walk(file, parts, entries)
            elsif file.stat.file?
              entries << relative
              raise Failure.new(:invalid_source) if entries.length > 100001
            else
              raise Failure.new(:unsafe_path)
            end
          end
        end
      rescue Errno::ELOOP, Errno::EACCES, Errno::EPERM
        raise Failure.new(:unsafe_path)
      rescue Errno::ENOENT, Errno::ENOTDIR
        raise Failure.new(:source_changed)
      end
  end
end
