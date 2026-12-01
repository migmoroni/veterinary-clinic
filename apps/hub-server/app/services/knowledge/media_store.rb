require "marcel"
require "tempfile"

module Knowledge
  class MediaStore
    EXTENSIONS = {
      "image/jpeg" => %w[.jpg .jpeg], "image/png" => %w[.png], "image/webp" => %w[.webp],
      "image/gif" => %w[.gif], "image/avif" => %w[.avif], "video/mp4" => %w[.mp4],
      "video/webm" => %w[.webm], "audio/mpeg" => %w[.mp3], "audio/ogg" => %w[.ogg],
      "application/pdf" => %w[.pdf]
    }.freeze

    def initialize(root:, check:)
      @root = Pathname.new(root)
      @check = check
    end

    def capture!(tree:, entry:, content_type:)
      path = entry.fetch("path")
      digest = entry.fetch("sha256")
      unless /\A[0-9a-f]{64}\z/.match?(digest) && entry.fetch("bytes").between?(1, 8 * 1024**3) &&
          EXTENSIONS.fetch(content_type, []).include?(File.extname(path).downcase)
        raise Failure.new(:invalid_media)
      end
      descriptor = { "sha256" => digest, "bytes" => entry.fetch("bytes"),
        "contentType" => content_type, "path" => "objects/#{digest}" }
      destination = @root.join(digest)
      if destination.exist? || destination.symlink?
        verify!(descriptor)
        return descriptor
      end
      Tempfile.create([ ".object-", ".part" ], @root, binmode: true) do |output|
        actual = tree.transfer(path, limit: entry.fetch("bytes"), output: output) { @check.call }
        raise Failure.new(:invalid_media) unless actual == entry.values_at("bytes", "sha256")
        output.flush
        output.rewind
        raise Failure.new(:invalid_media) unless Marcel::Magic.by_magic(output)&.type == content_type
        output.rewind
        copied_digest = Digest::SHA256.new
        while (block = output.read(FileTree::BLOCK_SIZE))
          @check.call
          copied_digest.update(block)
        end
        unless output.size == entry.fetch("bytes") && copied_digest.hexdigest == digest
          raise Failure.new(:invalid_media)
        end
        @check.call
        output.chmod(0o444)
        output.fsync
        File.rename(output.path, destination)
        File.open(@root, File::RDONLY | File::NOFOLLOW, &:fsync)
      end
      descriptor
    rescue Failure => error
      raise if %w[unsafe_path invalid_media build_cancelled build_timeout build_resource_limit].include?(error.code)
      raise Failure.new(:invalid_media, location: { "file" => path })
    rescue IOError, EOFError
      raise Failure.new(:invalid_media, location: { "file" => path })
    end

    def verify!(descriptor)
      path = descriptor.fetch("path")
      unless path == "objects/#{descriptor.fetch('sha256')}" && /\Aobjects\/[0-9a-f]{64}\z/.match?(path)
        raise Failure.new(:invalid_media)
      end
      FileTree.open(@root) do |tree|
        inspect = lambda do |file|
          unless file.stat.mode & 0o222 == 0 && Marcel::Magic.by_magic(file)&.type == descriptor.fetch("contentType")
            raise Failure.new(:invalid_media)
          end
          file.fsync
        end
        actual = tree.transfer(descriptor.fetch("sha256"), limit: descriptor.fetch("bytes"), inspect: inspect) { @check.call }
        raise Failure.new(:invalid_media) unless actual == descriptor.values_at("bytes", "sha256")
      end
      File.open(@root, File::RDONLY | File::NOFOLLOW, &:fsync)
      @check.call
    rescue Failure => error
      raise if %w[unsafe_path invalid_media build_cancelled build_timeout].include?(error.code)
      raise Failure.new(:invalid_media)
    end

    def remove_temporary_files!
      Dir.glob(@root.join(".object-*.part")).each { |path| File.unlink(path) }
    end
  end
end
