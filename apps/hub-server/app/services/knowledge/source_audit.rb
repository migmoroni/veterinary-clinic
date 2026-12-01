module Knowledge
  class SourceAudit
    Revision = Data.define(:id, :locales, :file_count, :total_bytes)

    def initialize(root:)
      @root = root
    end

    def call
      bytes = FileTree.open(@root) { |tree| tree.read("source.json", limit: FileTree::JSON_LIMIT) }
      manifest = Contracts.validate!("source", Contracts.parse(bytes))
      files = manifest.fetch("files")
      revision = Revision.new(id: Digest::SHA256.hexdigest(bytes), locales: manifest.fetch("locales"),
        file_count: files.size, total_bytes: files.sum { |entry| entry.fetch("bytes") })
      raise Failure.new(:invalid_source) if revision.total_bytes > SourceSnapshot::MAX_TOTAL_BYTES
      RevisionSnapshot.new(revision, root: @root, check: -> { }).verify!
      contract = SourceContract.new(root: @root, manifest: manifest)
      contract.validate!
      records = contract.records
      rows = records.kinds.sort.to_h { |kind| [ kind, records[kind].count ] }
      translations = manifest.fetch("locales").to_h do |locale|
        [ locale, records["translation"].count { |row| row.fetch("locale") == locale } ]
      end
      RevisionSnapshot.new(revision, root: @root, check: -> { }).verify!
      { "status" => "PASS", "sourceDigest" => revision.id, "locales" => revision.locales,
        "fileCount" => revision.file_count, "totalBytes" => revision.total_bytes,
        "rows" => rows, "translationsByLocale" => translations,
        "filesByKind" => files.group_by { |entry| entry.fetch("kind") }.transform_values(&:size) }
    end
  end
end
