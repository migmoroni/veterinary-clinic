require "test_helper"
require_relative "../support/editorial_fixture"

class EditorialProjectionTest < ActiveSupport::TestCase
  setup do
    @root = Pathname.new(Dir.mktmpdir("hub-editorial-projection-"))
    @fixture = EditorialFixture.new(@root.join("source"))
    @stage = @root.join("stage")
    @objects = @root.join("objects")
    FileUtils.mkdir_p([ @stage, @objects ])
    contract = Knowledge::SourceContract.new(root: @fixture.root, manifest: @fixture.manifest)
    assert contract.validate!
    @projection = Knowledge::EditorialProjection.new(root: @fixture.root, manifest: @fixture.manifest,
      records: contract.records, stage: @stage, objects_root: @objects, locales: %w[en-US pt-BR], check: -> { })
    digest = @projection.prepare!
    @payload = { "protocolVersion" => 1, "releaseId" => SecureRandom.uuid, "sourceRevisionId" => @fixture.digest,
      "codeRevision" => "a" * 40, "locales" => %w[en-US pt-BR], "revisionRoot" => @fixture.root.to_s,
      "stagingRoot" => @stage.to_s, "parentPid" => Process.pid,
      "limits" => Knowledge::PipelineProcess::LIMITS, "editorialDigest" => digest }
  end

  teardown do
    FileUtils.chmod_R(0o700, @root)
    FileUtils.remove_entry(@root)
  end

  test "the producer output is checked against the sealed editorial rows and objects" do
    report = Knowledge::PipelineProcess.new.call(@payload)
    report.fetch("artifacts").each { |artifact| Knowledge::CatalogArtifact.verify!(@stage.join(artifact.fetch("path")), artifact) }
    @projection.verify!(report)
    assert_not @stage.join(".editorial").exist?
  end

  test "changing HTML and recomputing both catalog hashes does not bypass the editorial comparison" do
    report = Knowledge::PipelineProcess.new.call(@payload)
    artifact = report.fetch("artifacts").first
    path = @stage.join(artifact.fetch("path"))
    SQLite3::Database.new(path.to_s) do |database|
      database.execute("UPDATE documents SET html='<p>Changed</p>'")
      artifact["contentDigest"] = Knowledge::CatalogArtifact.logical_digest(database, artifact.fetch("locale"))
      database.execute("UPDATE catalog_metadata SET content_digest=?", [ artifact.fetch("contentDigest") ])
    end
    artifact["sha256"] = Digest::SHA256.file(path).hexdigest
    artifact["bytes"] = File.size(path)
    Knowledge::CatalogArtifact.verify!(path, artifact)
    error = assert_raises(Knowledge::Failure) { @projection.verify!(report) }
    assert_equal "invalid_pipeline_result", error.code
  end

  test "the child cannot substitute its input files or the media inventory" do
    report = Knowledge::PipelineProcess.new.call(@payload)
    File.open(@stage.join(".editorial/documents.jsonl"), "a") { |file| file.write("{}\n") }
    error = assert_raises(Knowledge::Failure) { @projection.verify!(report) }
    assert_equal "invalid_pipeline_result", error.code
    File.binwrite(@stage.join("media.json"), "changed")
    error = assert_raises(Knowledge::Failure) { @projection.verify!(report) }
    assert_equal "invalid_pipeline_result", error.code
  end

  test "the pipeline rejects a prepared file or digest that does not match the worker seal" do
    @payload["editorialDigest"] = "f" * 64
    error = assert_raises(Knowledge::Failure) { Knowledge::PipelineProcess.new.call(@payload) }
    assert_equal "invalid_source", error.code
    @payload["editorialDigest"] = Digest::SHA256.file(@stage.join(".editorial/editorial.json")).hexdigest
    File.open(@stage.join(".editorial/assets.jsonl"), "a") { |file| file.write("{}\n") }
    error = assert_raises(Knowledge::Failure) { Knowledge::PipelineProcess.new.call(@payload) }
    assert_equal "invalid_source", error.code
  end

  test "a media object changed after the child exits prevents finalization" do
    report = Knowledge::PipelineProcess.new.call(@payload)
    object = @objects.join(Dir.children(@objects).first)
    File.chmod(0o600, object)
    File.binwrite(object, "changed")
    error = assert_raises(Knowledge::Failure) { @projection.verify!(report) }
    assert_equal "invalid_media", error.code
  end
end
