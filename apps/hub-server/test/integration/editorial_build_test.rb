require "test_helper"
require_relative "../support/editorial_fixture"
require_relative "../support/hub_processes"

class EditorialBuildTest < ActiveSupport::TestCase
  include HubProcesses

  setup do
    @directory = Dir.mktmpdir("hub-editorial-processes-")
    @environment = {
      "RAILS_ENV" => "test",
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32), "SECRET_KEY_BASE" => SecureRandom.hex(64),
      "HUB_CODE_REVISION" => "a" * 40
    }
    @fixture = EditorialFixture.new(@environment.fetch("HUB_SOURCE_ROOT"))
    @processes = []
    output, error, status = rails_command("hub:db:init", env: @environment)
    assert status.success?, output + error
    start_web
    start_worker
  end

  teardown do
    @processes&.reverse_each { |pid| stop_process(pid) }
    FileUtils.chmod_R(0o700, @directory)
    FileUtils.remove_entry(@directory)
  end

  test "the real API worker builds localized documents references and shared immutable objects" do
    capture_revision
    release = completed_release
    assert Knowledge::Contracts.schema("release").valid?(release)
    descriptor = release.fetch("mediaManifest")
    path = release_directory(release).join(descriptor.fetch("path"))
    assert_equal descriptor.fetch("sha256"), Digest::SHA256.file(path).hexdigest
    assert_equal descriptor.fetch("bytes"), File.size(path)
    manifest = JSON.parse(File.read(path))
    assert Knowledge::Contracts.schema("media-manifest").valid?(manifest)
    assert_equal 2, descriptor.fetch("objectCount")
    assert_equal 2, Dir.children(objects_directory).size
    assert_equal manifest.fetch("objects").sum { |object| object.fetch("bytes") }, descriptor.fetch("totalBytes")
    assert_equal manifest.fetch("objects").map { |object| object.fetch("sha256") }.sort,
      manifest.fetch("objects").map { |object| object.fetch("sha256") }
    manifest.fetch("objects").each do |object|
      stored = objects_directory.join(object.fetch("sha256"))
      assert_equal object.fetch("sha256"), Digest::SHA256.file(stored).hexdigest
      assert_equal object.fetch("bytes"), File.size(stored)
      assert_equal 0, File.stat(stored).mode & 0o222
    end
    release.fetch("artifacts").each do |artifact|
      locale = artifact.fetch("locale")
      SQLite3::Database.new(release_directory(release).join(artifact.fetch("path")).to_s, readonly: true) do |database|
        assert_equal "ok", database.get_first_value("PRAGMA integrity_check")
        assert_empty database.execute("PRAGMA foreign_key_check")
        assert_equal 1, database.get_first_value("SELECT COUNT(*) FROM documents")
        section_id, title, position, markdown, html = database.get_first_row(
          "SELECT s.id, s.title, s.position, d.markdown, d.html FROM sections s JOIN documents d ON d.section_id=s.id")
        assert_equal @fixture.records.fetch("section").first.fetch("id"), section_id
        assert_equal "Sobre #{locale}", title
        assert_equal 0, position
        assert_equal File.read(@fixture.root.join("documents/about-#{locale}.md")), markdown
        assert_includes html, "<strong>Conhecimento 🐾</strong> aỹ."
        assert_includes html, "<table>"
        assert_includes html, "alt=\"Alternativa #{locale}\""
        assert_not_includes html, "<script"
        assert_equal [ @fixture.records.fetch("manufacturer").first.fetch("id") ],
          database.execute("SELECT entity_id FROM document_entities").flatten
        assert_equal %w[photo reference], database.execute("SELECT asset_key FROM document_assets ORDER BY asset_key").flatten
        assert_equal 3, database.get_first_value("SELECT COUNT(*) FROM assets")
        assert_equal 4, database.get_first_value("SELECT COUNT(*) FROM media")
        assert_equal 1, database.get_first_value("SELECT COUNT(DISTINCT sha256) FROM assets WHERE asset_key LIKE 'photo%'")
        assert_equal [ [ "Legenda #{locale}", "Alternativa #{locale}" ] ],
          database.execute("SELECT DISTINCT caption, alt FROM media WHERE asset_key='photo'")
        assert_equal manifest.fetch("objects").map { |object| object.values_at("sha256", "bytes", "contentType", "path") },
          database.execute("SELECT DISTINCT sha256, bytes, content_type, object_path FROM assets ORDER BY sha256")
      end
    end
    assert_equal %w[en-US.sqlite3 media.json pt-BR.sqlite3 report.json], Dir.children(release_directory(release)).sort
    paths = release.fetch("artifacts").map { |artifact| release_directory(release).join(artifact.fetch("path")).to_s }
    output, error, status = Open3.capture3({ "CARGO_NET_OFFLINE" => "true" }, "cargo", "run", "--offline", "--locked",
      "--quiet", "-p", "vet-engine", "--example", "verify_knowledge_catalog", "--", *paths,
      chdir: Rails.root.join("../.."))
    assert status.success?, error
    JSON.parse(output).each do |result|
      locale = result.fetch("locale")
      assert_equal "Sobre #{locale}", result.fetch("documents").first.fetch("title")
      assert_includes result.fetch("documents").first.fetch("html"), "Conhecimento 🐾"
      assert_equal 4, result.fetch("media").size
      result.fetch("media").select { |row| row.fetch("assetKey") == "photo" }.each do |row|
        assert_equal "Alternativa #{locale}", row.fetch("alt")
        assert_equal "objects/#{row.fetch('sha256')}", row.fetch("objectPath")
      end
    end
    assert_equal "404", request("GET", "/knowledge/manifest").code
  end

  test "localized edits preserve the other catalog and object bytes while media changes preserve editorial keys" do
    capture_revision
    original = completed_release
    object_stats = Dir.children(objects_directory).to_h do |name|
      path = objects_directory.join(name)
      [ name, [ File.stat(path).ino, File.mtime(path) ] ]
    end
    row = @fixture.records.fetch("media").find { |record| record.fetch("assetKey") == "photo" }
    row.fetch("alts")["pt-BR"] = "Nova alternativa 🐾"
    @fixture.write("documents/about-pt-BR.md", "# Revisão\n\n![Nova alternativa 🐾](asset:photo)\n", "document")
    @fixture.write!
    capture_revision
    localized = completed_release
    original.fetch("artifacts").zip(localized.fetch("artifacts")).each do |before, after|
      if before.fetch("locale") == "en-US"
        assert_equal before, after
      else
        assert_not_equal before.fetch("contentDigest"), after.fetch("contentDigest")
      end
    end
    object_stats.each do |name, stats|
      path = objects_directory.join(name)
      assert_equal stats, [ File.stat(path).ino, File.mtime(path) ]
    end
    assert_equal original.fetch("mediaManifest"), localized.fetch("mediaManifest")
    @fixture.write("assets/photo.png", EditorialFixture.png(99), "asset")
    @fixture.seal!
    capture_revision
    changed = completed_release
    assert_equal 3, Dir.children(objects_directory).size
    assert_equal 2, changed.fetch("mediaManifest").fetch("objectCount")
    original.fetch("artifacts").zip(changed.fetch("artifacts")).each do |before, after|
      assert_not_equal before.fetch("contentDigest"), after.fetch("contentDigest")
      SQLite3::Database.new(release_directory(changed).join(after.fetch("path")).to_s, readonly: true) do |database|
        assert_equal %w[photo photo:copy reference], database.execute("SELECT asset_key FROM assets ORDER BY asset_key").flatten
        assert_equal @fixture.records.fetch("product").first.fetch("id"), database.get_first_value("SELECT id FROM products")
      end
    end
  end

  test "invalid documents and divergent MIME fail the job without registering a release" do
    cases = [
      [ "<script>alert(1)</script>", "invalid_document" ],
      [ "[Ausente](entity:missing)", "invalid_document" ],
      [ "![Ausente](asset:missing)", "invalid_document" ],
      [ "![Externa](https://example.test/photo.png)", "invalid_document" ],
      [ "\xff".b, "invalid_document" ]
    ]
    cases.each do |text, code|
      @fixture.write("documents/about-pt-BR.md", text, "document")
      @fixture.seal!
      capture_revision
      assert_failed_build(code)
    end
    @fixture.write("documents/about-pt-BR.md", "# Válido\n", "document")
    @fixture.write("assets/photo.png", "%PDF-1.4\n%%EOF\n", "asset")
    @fixture.seal!
    capture_revision
    assert_failed_build("invalid_media")
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_releases")
    assert_empty Dir.glob(File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test/.build-*-*"))
    assert_empty Dir.glob(objects_directory.join(".object-*.part"))
  end

  test "editorial source paths and record order do not alter public content or duplicate objects" do
    capture_revision
    original = completed_release
    @fixture.file_kinds.to_a.each do |path, kind|
      next unless %w[document asset].include?(kind)
      destination = "moved/#{path}"
      @fixture.write(destination, File.binread(@fixture.root.join(path)), kind)
      File.unlink(@fixture.root.join(path))
      @fixture.file_kinds.delete(path)
      @fixture.records.fetch("section").each do |section|
        section.fetch("documents").transform_values! { |value| value == path ? destination : value }
      end
      @fixture.records.fetch("media").each { |row| row["path"] = destination if row.fetch("path") == path }
    end
    @fixture.records.each_value(&:reverse!)
    @fixture.write!
    capture_revision
    reordered = completed_release
    assert_not_equal original.fetch("sourceRevisionId"), reordered.fetch("sourceRevisionId")
    assert_equal original.fetch("artifacts"), reordered.fetch("artifacts")
    assert_equal original.fetch("mediaManifest"), reordered.fetch("mediaManifest")
    assert_equal 2, Dir.children(objects_directory).size
  end

  test "a changed captured file and a corrupted stored object cannot become a successful release" do
    capture_revision
    source = Pathname.new(@environment.fetch("HUB_STATE_ROOT")).join("revisions/test", @fixture.digest, "assets/photo.png")
    File.chmod(0o600, source)
    File.binwrite(source, EditorialFixture.png(99))
    assert_failed_build("invalid_source")
    File.binwrite(source, EditorialFixture.png)
    File.chmod(0o444, source)
    release = completed_release
    png = JSON.parse(File.read(release_directory(release).join("media.json"))).fetch("objects").find do |object|
      object.fetch("contentType") == "image/png"
    end
    object = objects_directory.join(png.fetch("sha256"))
    File.chmod(0o600, object)
    File.binwrite(object, "invalid bytes")
    assert_failed_build("invalid_media")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_releases")
  end

  test "source traversal symlinks and inconsistent asset identities are rejected through the API" do
    @fixture.records.fetch("media").last["path"] = "../outside.png"
    @fixture.write!
    result = wait_for_run(JSON.parse(capture.body).fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "invalid_source", result.dig("error", "code")
    @fixture.records.fetch("media").last["path"] = "assets/photo.png"
    @fixture.records.fetch("media").last["assetKey"] = "reference"
    @fixture.write!
    result = wait_for_run(JSON.parse(capture.body).fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "invalid_source", result.dig("error", "code")
    @fixture.records.fetch("media").last["assetKey"] = "photo:copy"
    @fixture.write!
    path = @fixture.root.join("assets/photo.png")
    File.unlink(path)
    File.binwrite(File.join(@directory, "outside.png"), EditorialFixture.png)
    File.symlink(File.join(@directory, "outside.png"), path)
    result = wait_for_run(JSON.parse(capture.body).fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "unsafe_path", result.dig("error", "code")
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_releases")
  end

  private
    def capture_revision
      result = wait_for_run(JSON.parse(capture.body).fetch("id"))
      assert_equal "succeeded", result.fetch("status"), result.inspect
    end

    def completed_release
      result = wait_for_run(JSON.parse(build.body).fetch("id"))
      assert_equal "succeeded", result.fetch("status"), result.inspect
      result.fetch("release")
    end

    def assert_failed_build(code)
      result = wait_for_run(JSON.parse(build.body).fetch("id"))
      assert_equal "failed", result.fetch("status"), result.inspect
      assert_equal code, result.dig("error", "code")
      assert_nil result["release"]
      assert Knowledge::Contracts.schema("run").valid?(result)
    end

    def build
      request("POST", "/admin/builds", body: { sourceRevisionId: @fixture.digest, locales: %w[pt-BR en-US] },
        headers: { "Idempotency-Key" => SecureRandom.uuid })
    end

    def release_directory(release)
      Pathname.new(@environment.fetch("HUB_STATE_ROOT")).join("releases/test", release.fetch("id"))
    end

    def objects_directory
      Pathname.new(@environment.fetch("HUB_STATE_ROOT")).join("objects/test")
    end
end
