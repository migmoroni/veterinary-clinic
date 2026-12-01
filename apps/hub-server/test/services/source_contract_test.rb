require "test_helper"
require_relative "../support/source_fixture"
require "sqlite3"

class SourceContractTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir("hub-source-contract-")
    @fixture = SourceFixture.new(@root)
  end

  teardown do
    FileUtils.chmod_R(0o700, @root)
    FileUtils.remove_entry(@root)
    if @state_root
      FileUtils.chmod_R(0o700, @state_root)
      FileUtils.remove_entry(@state_root)
    end
  end

  test "all closed schemas validate against their declared meta schema" do
    Dir[Rails.root.join("contracts/*.schema.json")].each do |path|
      schema = Knowledge::Contracts.parse(File.binread(path))
      assert_empty JSONSchemer.validate_schema(schema).to_a, path
    end
  end

  test "a complete fixture includes every catalog translations documents and media" do
    assert validate_source
    assert_equal 6, @fixture.manifest.fetch("locales").size
  end

  test "unknown fields duplicate JSON keys and invalid UTF8 are rejected" do
    @fixture.records["product"].first["arbitrary"] = 1
    assert_invalid_source
    assert_raises(Knowledge::Failure) { Knowledge::Contracts.parse('{"id":1,"id":2}') }
    assert_raises(Knowledge::Failure) { Knowledge::Contracts.parse("{\"id\":\"\xff\"}".b) }
  end

  test "JSON Schema uses ECMA anchors for digests IDs and trimmed text" do
    assert_not Knowledge::Contracts.schema("capture-request").valid?({ "sourceDigest" => "a" * 64 + "\n" })
    validator = Knowledge::Contracts.schema("authoring").ref("#/$defs/translation/properties/name")
    assert_not validator.valid?("nome\n")
    @fixture.records["product"].first["id"] += "\n"
    assert_invalid_source
  end

  test "validation reports the relative file and record without including its values" do
    @fixture.records["product"].first["manufacturerId"] = SecureRandom.uuid
    error = assert_raises(Knowledge::Failure) { validate_source }
    assert_equal({ "file" => "records/product.json", "record" => 0 }, error.location)
    assert_not_includes JSON.generate(error.as_json), @root
    assert_not_includes JSON.generate(error.as_json), @fixture.records["product"].first.fetch("manufacturerId")
  end

  test "every record kind rejects fields outside its closed schema" do
    @fixture.records.each do |kind, rows|
      assert_not Knowledge::Contracts.record_schema(kind).valid?(rows.first.merge("arbitrary" => true)), kind
    end
  end

  test "missing translations duplicate IDs and broken relations are rejected" do
    @fixture.records["translation"].pop
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["product"] << @fixture.records["product"].first.dup
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["product"].first["manufacturerId"] = SecureRandom.uuid
    assert_invalid_source
  end

  test "cycles and parents in a different taxonomy are rejected" do
    term = @fixture.records["term"].first
    term["parentId"] = term.fetch("id")
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["term"].first["parentId"] = "life:root"
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["place"].first["parentId"] = "br"
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    term = @fixture.records["term"].first
    child = term.merge("id" => "product:child", "parentId" => term.fetch("id"))
    term["parentId"] = child.fetch("id")
    @fixture.records["term"] << child
    assert_invalid_source
  end

  test "classification cardinality applies across descendants of an axis" do
    @fixture.records["taxonomy"] << {
      "id" => "product-classifications", "domain" => "product", "purpose" => "classification", "labels" => @fixture.labels("Classificação")
    }
    axis = { "id" => "origin", "taxonomyId" => "product-classifications", "parentId" => nil,
      "position" => 0, "rank" => nil, "maxSelections" => 1, "labels" => @fixture.labels("Origem") }
    @fixture.records["term"] << axis
    %w[natural synthetic].each_with_index do |id, position|
      @fixture.records["term"] << axis.merge("id" => id, "parentId" => "origin", "position" => position, "maxSelections" => nil)
      @fixture.records["association"] << { "entityId" => @fixture.records["product"].first.fetch("id"),
        "termId" => id, "relation" => "classification", "position" => position }
    end
    assert_invalid_source
    @fixture.records["association"].pop
    assert validate_source
  end

  test "life metrics coordinates protocol kinds and document pointers are checked" do
    @fixture.records["life_metric"].first["liveWeightKgMin"] = 30
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["place"].first["longitude"] = nil
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["product"].first["treatmentKind"] = "antiparasitic"
    assert_invalid_source
    @fixture = SourceFixture.new(@root)
    @fixture.records["section"].first["documents"]["pt-BR"] = "assets/reference.pdf"
    assert_invalid_source
  end

  test "media collection positions and primary selection are unique" do
    other = @fixture.records["media"].first.merge("id" => SecureRandom.uuid, "position" => 1)
    @fixture.records["media"] << other
    assert_invalid_source
  end

  test "native producer SQLite creates a closed file readable in readonly mode" do
    path = File.join(@root, "catalog.sqlite3")
    SQLite3::Database.new(path) do |database|
      database.execute_batch(File.read(Rails.root.join("contracts/catalog.sql")))
      database.execute("INSERT INTO catalog_metadata VALUES (1, 1, 'pt-BR', ?)", [ "a" * 64 ])
      assert_raises(SQLite3::ConstraintException) do
        database.execute("INSERT INTO documents VALUES ('missing-section', 'Texto', '<p>Texto</p>')")
      end
    end
    SQLite3::Database.new(path, readonly: true) do |database|
      assert_equal "pt-BR", database.get_first_value("SELECT locale FROM catalog_metadata")
      assert_equal "ok", database.get_first_value("PRAGMA integrity_check")
      assert_empty database.execute("PRAGMA foreign_key_check")
    end
  end

  test "a source changed after copying never becomes a finalized revision" do
    service = snapshot_service
    listener = lambda do |event|
      if event.payload[:capture_id] == @capture_id
        File.binwrite(@fixture.root.join("assets/reference.pdf"), "changed during capture")
      end
    end
    ActiveSupport::Notifications.subscribed(listener, "knowledge.source_copied") do
      error = assert_raises(Knowledge::Failure) { service.capture! }
      assert_equal "source_changed", error.code
    end
    assert_empty Dir.glob(File.join(@state_root, "revisions/.capture-*"))
    assert_empty Dir.children(File.join(@state_root, "revisions"))
  end

  test "disk exhaustion cleans staging and cannot publish a revision" do
    failing_writer = Class.new(Knowledge::SourceSnapshot) do
      private
        def copy_files(_source)
          raise Errno::ENOSPC
        end
    end
    error = assert_raises(Knowledge::Failure) { snapshot_service(implementation: failing_writer).capture! }
    assert_equal "insufficient_storage", error.code
    assert_empty Dir.glob(File.join(@state_root, "revisions/.capture-*"))
    assert_empty Dir.children(File.join(@state_root, "revisions"))
  end

  test "binary files larger than one buffer preserve their exact bytes" do
    bytes = (0..255).to_a.pack("C*") * 2049
    File.binwrite(@fixture.root.join("assets/reference.pdf"), bytes)
    @fixture.seal!
    snapshot_service.capture!
    result = File.join(@state_root, "revisions", @fixture.digest, "assets/reference.pdf")
    assert_equal bytes.bytesize, File.size(result)
    assert_equal Digest::SHA256.hexdigest(bytes), Digest::SHA256.file(result).hexdigest
  end

  test "metadata and total source limits are checked before copying" do
    manifest = @fixture.manifest
    manifest.fetch("files").find { |entry| entry["kind"] == "product" }["bytes"] = Knowledge::FileTree::JSON_LIMIT + 1
    bytes = JSON.generate(manifest)
    File.binwrite(@fixture.root.join("source.json"), bytes)
    error = assert_raises(Knowledge::Failure) { snapshot_service(digest: Digest::SHA256.hexdigest(bytes)).capture! }
    assert_equal "invalid_source", error.code
    @fixture.write!
    manifest = @fixture.manifest
    manifest["files"] = 9.times.map { |index| { "path" => "assets/#{index}.bin", "kind" => "asset", "bytes" => 8 * 1024**3, "sha256" => "a" * 64 } }
    bytes = JSON.generate(manifest)
    File.binwrite(@fixture.root.join("source.json"), bytes)
    error = assert_raises(Knowledge::Failure) { snapshot_service(digest: Digest::SHA256.hexdigest(bytes)).capture! }
    assert_equal "invalid_source", error.code
    assert_empty Dir.children(File.join(@state_root, "revisions"))
  end

  test "duplicate snapshots reuse only a fully verified immutable directory" do
    snapshot_service.capture!
    snapshot_service.capture!
    assert_equal [ ".publish.lock", @fixture.digest ], Dir.children(File.join(@state_root, "revisions")).sort
    path = File.join(@state_root, "revisions", @fixture.digest, "assets/reference.pdf")
    File.chmod(0o600, path)
    File.binwrite(path, "corrupted snapshot")
    error = assert_raises(Knowledge::Failure) { snapshot_service.capture! }
    assert_equal "capture_failed", error.code
    assert_empty Dir.glob(File.join(@state_root, "revisions/.capture-*"))
  end

  test "traversal and a self referencing source manifest are rejected before copying" do
    [ "../outside", "source.json" ].each do |path|
      manifest = @fixture.manifest
      manifest.fetch("files").first["path"] = path
      bytes = JSON.generate(manifest)
      File.binwrite(@fixture.root.join("source.json"), bytes)
      error = assert_raises(Knowledge::Failure) do
        snapshot_service(digest: Digest::SHA256.hexdigest(bytes)).capture!
      end
      assert_equal "invalid_source", error.code
      assert_empty Dir.glob(File.join(@state_root, "revisions/.capture-*"))
      @fixture.write!
    end
  end

  private
    def validate_source
      @fixture.write!
      Knowledge::SourceContract.new(root: @root, manifest: @fixture.manifest).validate!
    end

    def assert_invalid_source
      error = assert_raises(Knowledge::Failure) { validate_source }
      assert_equal "invalid_source", error.code
    end

    def snapshot_service(implementation: Knowledge::SourceSnapshot, digest: @fixture.digest)
      @state_root ||= Dir.mktmpdir("hub-source-capture-")
      FileUtils.mkdir_p(File.join(@state_root, "revisions"))
      @capture_id = SecureRandom.uuid
      implementation.new(source_root: @root, revisions_root: File.join(@state_root, "revisions"),
        expected_digest: digest, capture_id: @capture_id)
    end
end
