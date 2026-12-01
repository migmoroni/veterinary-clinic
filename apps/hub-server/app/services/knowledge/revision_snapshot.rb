module Knowledge
  class RevisionSnapshot
    def initialize(revision, root:, check:)
      @revision = revision
      @root = root
      @check = check
    end

    def verify!
      FileTree.open(@root) do |tree|
        bytes = tree.read("source.json", limit: FileTree::JSON_LIMIT)
        raise Failure.new(:invalid_source) unless Digest::SHA256.hexdigest(bytes) == @revision.id
        manifest = Contracts.validate!("source", Contracts.parse(bytes))
        entries = manifest.fetch("files")
        paths = entries.map { |entry| entry.fetch("path") }
        unless manifest.fetch("locales").sort == @revision.locales.sort &&
            entries.size == @revision.file_count && entries.sum { |entry| entry.fetch("bytes") } == @revision.total_bytes &&
            paths.map(&:downcase).uniq.size == paths.size && !paths.any? { |path| path.downcase == "source.json" } &&
            tree.files == [ "source.json", *paths ].sort
          raise Failure.new(:invalid_source)
        end
        entries.each do |entry|
          unless tree.transfer(entry.fetch("path"), limit: entry.fetch("bytes")) { @check.call } == entry.values_at("bytes", "sha256")
            raise Failure.new(:invalid_source, location: { "file" => entry.fetch("path") })
          end
        end
        manifest
      end
    rescue Failure => error
      raise if %w[build_cancelled build_timeout].include?(error.code)
      raise Failure.new(:invalid_source, location: error.location)
    end
  end
end
