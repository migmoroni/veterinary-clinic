module Knowledge
  class SourceManifest
    def initialize(root:)
      @root = Pathname.new(root)
    end

    def seal!
      FileTree.open(@root) do |tree|
        original = tree.read("source.json", limit: FileTree::JSON_LIMIT)
        manifest = Contracts.validate!("source", Contracts.parse(original))
        entries = manifest.fetch("files")
        expected = [ "source.json", *entries.map { |entry| entry.fetch("path") } ].sort
        raise Failure.new(:invalid_source) unless tree.files == expected && expected.map(&:downcase).uniq == expected.map(&:downcase)
        entries.each do |entry|
          limit = case entry.fetch("kind")
          when "asset" then 8 * 1024**3
          when "document" then MarkdownDocument::MAX_BYTES
          else FileTree::JSON_LIMIT
          end
          entry["bytes"], entry["sha256"] = tree.transfer(entry.fetch("path"), limit: limit)
        end
        Contracts.validate!("source", manifest)
        raise Failure.new(:invalid_source) if entries.sum { |entry| entry.fetch("bytes") } > SourceSnapshot::MAX_TOTAL_BYTES
        SourceContract.new(root: @root, manifest: manifest).validate!
        entries.each do |entry|
          unless tree.transfer(entry.fetch("path"), limit: entry.fetch("bytes")) == entry.values_at("bytes", "sha256")
            raise Failure.new(:source_changed)
          end
        end
        unless tree.files == expected && tree.read("source.json", limit: FileTree::JSON_LIMIT) == original
          raise Failure.new(:source_changed)
        end
        bytes = JSON.pretty_generate(manifest) + "\n"
        raise Failure.new(:invalid_source) if bytes.bytesize > FileTree::JSON_LIMIT
        tree.replace_manifest(bytes)
        Digest::SHA256.hexdigest(bytes)
      end
    rescue Errno::ENOSPC, Errno::EDQUOT
      raise Failure.new(:insufficient_storage)
    end
  end
end
