require "test_helper"
require_relative "../support/build_fixture"
require_relative "../support/hub_processes"

class BuildsTest < ActiveSupport::TestCase
  include HubProcesses

  setup do
    @directory = Dir.mktmpdir("hub-build-processes-")
    @environment = {
      "RAILS_ENV" => "test",
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32), "SECRET_KEY_BASE" => SecureRandom.hex(64),
      "HUB_CODE_REVISION" => "a" * 40
    }
    @fixture = BuildFixture.new(@environment.fetch("HUB_SOURCE_ROOT"))
    @processes = []
    output, error, status = rails_command("hub:db:init", env: @environment)
    assert status.success?, output + error
    start_web
  end

  teardown do
    @processes&.reverse_each { |pid| stop_process(pid) }
    FileUtils.chmod_R(0o700, @directory)
    FileUtils.remove_entry(@directory)
  end

  test "HTTP capture and build use a persistent worker and produce verified native SQLite releases" do
    capture_revision
    stop_process(@worker_pid)
    key = SecureRandom.uuid
    response = build(key: key)
    assert_equal "202", response.code, response.body
    run = JSON.parse(response.body)
    assert_equal "queued", run.fetch("status")
    assert_nil run["release"]
    assert Knowledge::Contracts.schema("run").valid?(run)
    assert_equal "/admin/runs/#{run.fetch('id')}", response["Location"]
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_releases")
    stop_process(@web_pid)
    start_web
    assert_equal "queued", lookup(run.fetch("id")).fetch("status")
    start_worker
    result = wait_for_run(run.fetch("id"))
    assert_equal "succeeded", result.fetch("status"), result.inspect
    assert Knowledge::Contracts.schema("run").valid?(result)
    release = result.fetch("release")
    assert Knowledge::Contracts.schema("release").valid?(release)
    assert_equal "validated", release.fetch("status")
    assert_equal %w[en-US pt-BR], release.fetch("locales")
    assert_equal @fixture.digest, release.fetch("sourceRevisionId")
    release.fetch("artifacts").each do |artifact|
      path = release_path(release, artifact)
      assert_equal artifact.fetch("sha256"), Digest::SHA256.file(path).hexdigest
      assert_equal artifact.fetch("bytes"), File.size(path)
      assert_equal 0, File.stat(path).mode & 0o222
      SQLite3::Database.new(path, readonly: true) do |connection|
        assert_equal "ok", connection.get_first_value("PRAGMA integrity_check")
        assert_empty connection.execute("PRAGMA foreign_key_check")
        assert_equal artifact.fetch("locale"), connection.get_first_value("SELECT locale FROM catalog_metadata")
        assert_in_delta 0.123456789012345, connection.get_first_value("SELECT live_weight_kg_min FROM life_metrics"), 1e-15
        assert_in_delta(-15.1234567890123, connection.get_first_value("SELECT latitude FROM places"), 1e-13)
        ids = connection.get_first_row("SELECT p.id, m.id, i.id FROM products p JOIN manufacturers m ON p.manufacturer_id=m.id JOIN product_ingredients pi ON pi.product_id=p.id JOIN active_ingredients i ON i.id=pi.ingredient_id")
        assert_equal %w[product manufacturer active_ingredient].map { |kind| @fixture.records.fetch(kind).first.fetch("id") }, ids
        assert_equal "strasse", connection.get_first_value("SELECT normalized_alias FROM aliases WHERE alias='Straße' LIMIT 1")
        expected = artifact.fetch("locale") == "pt-BR" ? "Ação veterinária 🐾" : "Veterinary care 🐾"
        assert_equal expected, connection.get_first_value("SELECT name FROM entities WHERE kind='product'")
        assert_includes connection.execute("PRAGMA index_list(products)").map { |row| row[1] }, "products_manufacturer"
      end
    end
    verify_with_engine(release)
    metadata = request("GET", "/admin/releases/#{release.fetch('id')}")
    assert_equal "200", metadata.code
    assert_equal release, JSON.parse(metadata.body)
    assert_equal "no-store", metadata["Cache-Control"]
    assert_equal "401", request("GET", "/admin/releases/#{release.fetch('id')}", headers: { "Authorization" => "" }).code
    assert_equal "404", request("GET", "/knowledge/artifacts/#{release.fetch('id')}").code
    assert_equal run.fetch("id"), JSON.parse(build(key: key).body).fetch("id")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_releases")
    assert_empty Dir.glob(File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test/.build-*-*"))
  end

  test "path and discovery order do not change artifacts and a translated edit affects only its locale" do
    capture_revision
    original = completed_release
    @fixture.file_kinds.to_a.reverse_each do |path, kind|
      data = JSON.generate(JSON.parse(File.read(@fixture.root.join(path))).reverse)
      @fixture.write("reordered/#{File.basename(path)}", data, kind)
      @fixture.file_kinds.delete(path)
      File.unlink(@fixture.root.join(path))
    end
    @fixture.seal!
    capture_revision
    reordered = completed_release
    assert_not_equal original.fetch("sourceRevisionId"), reordered.fetch("sourceRevisionId")
    assert_equal original.fetch("artifacts"), reordered.fetch("artifacts")
    @fixture.records.fetch("translation").find do |row|
      row.fetch("entityId") == @fixture.records.fetch("product").first.fetch("id") && row.fetch("locale") == "pt-BR"
    end["name"] = "Outra ação 🐾"
    @fixture.file_kinds.keys.each { |path| File.unlink(@fixture.root.join(path)) }
    @fixture.file_kinds.clear
    @fixture.write!
    capture_revision
    changed = completed_release
    original.fetch("artifacts").zip(changed.fetch("artifacts")).each do |before, after|
      if before.fetch("locale") == "en-US"
        assert_equal before, after
      else
        assert_not_equal before.fetch("contentDigest"), after.fetch("contentDigest")
      end
      SQLite3::Database.new(release_path(changed, after), readonly: true) do |connection|
        assert_equal @fixture.records.fetch("product").first.fetch("id"), connection.get_first_value("SELECT id FROM products")
      end
    end
  end

  test "closed requests idempotency and real enqueue failure cannot create partial operations" do
    capture_revision
    stop_process(@worker_pid)
    key = SecureRandom.uuid
    replies = 2.times.map { Thread.new { build(key: key) } }.map(&:value)
    assert_equal [ "202", "202" ], replies.map(&:code), replies.map(&:body).inspect
    run_id = JSON.parse(replies.first.body).fetch("id")
    assert_equal run_id, JSON.parse(build(key: key, locales: %w[en-US pt-BR]).body).fetch("id")
    assert_equal "409", build(key: key, locales: [ "pt-BR" ]).code
    cases = [
      [ { body: "" }, "400" ],
      [ { body: { sourceRevisionId: @fixture.digest, locales: [] } }, "400" ],
      [ { body: { sourceRevisionId: @fixture.digest, locales: %w[pt-BR pt-BR] } }, "400" ],
      [ { body: { sourceRevisionId: @fixture.digest, locales: [ "xx-XX" ] } }, "400" ],
      [ { body: { sourceRevisionId: @fixture.digest, locales: [ "pt-BR" ], root: "/tmp" } }, "400" ],
      [ { body: '{"sourceRevisionId":"a","sourceRevisionId":"b","locales":["pt-BR"]}' }, "400" ],
      [ { body: { sourceRevisionId: "b" * 64, locales: [ "pt-BR" ] } }, "404" ],
      [ { headers: { "Authorization" => "" } }, "401" ],
      [ { headers: { "Content-Type" => "text/plain" } }, "415" ],
      [ { body: "x" * 2049 }, "413" ],
      [ { path: "/admin/builds?root=/tmp" }, "400" ],
      [ { key: "invalid" }, "400" ]
    ]
    cases.each do |arguments, status|
      response = build(**arguments)
      assert_equal status, response.code, response.body
      assert Knowledge::Contracts.schema("error").valid?(JSON.parse(response.body))
    end
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_runs WHERE operation='build'")
    database do |connection|
      connection.execute("CREATE TRIGGER reject_build BEFORE INSERT ON solid_queue_jobs BEGIN SELECT RAISE(ABORT, 'queue unavailable'); END")
    end
    assert_equal "503", build.code
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_runs WHERE operation='build'")
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_releases")
    assert_equal "404", request("GET", "/admin/releases/#{SecureRandom.uuid}").code
    assert_equal "400", request("GET", "/admin/releases/#{SecureRandom.uuid}?extra=1").code
  end

  test "editorial content is refused explicitly before its format stage" do
    FileUtils.remove_entry(@fixture.root)
    FileUtils.mkdir_p(@fixture.root)
    @fixture = SourceFixture.new(@fixture.root)
    capture_revision
    result = wait_for_run(JSON.parse(build.body).fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "unsupported_content", result.dig("error", "code")
    assert_nil result["release"]
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_releases")
  end

  private
    def verify_with_engine(release)
      paths = release.fetch("artifacts").map { |artifact| release_path(release, artifact) }
      output, error, status = Open3.capture3({ "CARGO_NET_OFFLINE" => "true" }, "cargo", "run", "--offline", "--locked",
        "--quiet", "-p", "vet-engine", "--example", "verify_knowledge_catalog", "--", *paths,
        chdir: Rails.root.join("../.."))
      assert status.success?, error
      JSON.parse(output).zip(release.fetch("artifacts")).each do |result, artifact|
        assert_equal artifact.fetch("locale"), result.fetch("locale")
        assert_equal artifact.fetch("contentDigest"), result.fetch("contentDigest")
        assert_in_delta 0.123456789012345, result.fetch("minWeightKg"), 1e-15
        assert_includes result.fetch("indexes"), "products_manufacturer"
        assert_equal @fixture.records.fetch("product").first.fetch("id"), result.fetch("relations").first.fetch("productId")
      end
    end

    def capture_revision
      start_worker unless @processes.include?(@worker_pid)
      result = wait_for_run(JSON.parse(capture.body).fetch("id"))
      assert_equal "succeeded", result.fetch("status"), result.inspect
    end

    def build(key: SecureRandom.uuid, locales: %w[pt-BR en-US], body: nil, path: "/admin/builds", headers: {})
      body ||= { sourceRevisionId: @fixture.digest, locales: locales }
      request("POST", path, body: body, headers: { "Idempotency-Key" => key }.merge(headers))
    end

    def completed_release
      response = build
      assert_equal "202", response.code, response.body
      result = wait_for_run(JSON.parse(response.body).fetch("id"))
      assert_equal "succeeded", result.fetch("status"), result.inspect
      result.fetch("release")
    end

    def release_path(release, artifact)
      File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test", release.fetch("id"), artifact.fetch("path"))
    end
end
