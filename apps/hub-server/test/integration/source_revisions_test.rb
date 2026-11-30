require "test_helper"
require_relative "../support/source_fixture"
require_relative "../support/hub_processes"

class SourceRevisionsTest < ActiveSupport::TestCase
  include HubProcesses
  setup do
    @directory = Dir.mktmpdir("hub-source-processes-")
    @environment = {
      "RAILS_ENV" => "test",
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32), "SECRET_KEY_BASE" => SecureRandom.hex(64),
      "HUB_CODE_REVISION" => "a" * 40
    }
    @fixture = SourceFixture.new(@environment.fetch("HUB_SOURCE_ROOT"))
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

  test "API and real worker close an immutable revision surviving a web restart" do
    key = SecureRandom.uuid
    response = capture(key: key)
    assert_equal "202", response.code
    run = JSON.parse(response.body)
    assert_equal "queued", run.fetch("status")
    assert Knowledge::Contracts.schema("run").valid?(run)
    assert_equal "/admin/runs/#{run.fetch('id')}", response["Location"]
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
    assert_equal 0, scalar("SELECT COUNT(*) FROM solid_queue_processes")

    stop_process(@web_pid)
    start_web
    assert_equal "queued", lookup(run.fetch("id")).fetch("status")
    start_worker
    result = wait_for_run(run.fetch("id"))
    assert_equal "succeeded", result.fetch("status"), result.inspect
    assert_equal "a" * 40, result.fetch("codeRevision")
    revision = result.fetch("sourceRevision")
    assert_equal @fixture.digest, revision.fetch("id")
    assert Knowledge::Contracts.schema("run").valid?(result)
    destination = File.join(@environment.fetch("HUB_STATE_ROOT"), "revisions/test", revision.fetch("id"))
    @fixture.manifest.fetch("files").each do |entry|
      path = File.join(destination, entry.fetch("path"))
      assert_equal entry.fetch("sha256"), Digest::SHA256.file(path).hexdigest
      assert_equal 0, File.stat(path).mode & 0o222
    end
    assert_equal 0, File.stat(destination).mode & 0o222
    assert_empty Dir.glob(File.join(@environment.fetch("HUB_STATE_ROOT"), "revisions/test/.capture-*"))
    assert_equal "succeeded", JSON.parse(capture(key: key).body).fetch("status")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_runs")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
    File.binwrite(@fixture.root.join("assets/reference.pdf"), "changed after capture")
    assert_equal @fixture.manifest.fetch("files").find { |entry| entry["kind"] == "asset" }.fetch("sha256"),
      Digest::SHA256.file(File.join(destination, "assets/reference.pdf")).hexdigest
  end

  test "concurrent identical requests enqueue once and conflicting payload returns 409" do
    key = SecureRandom.uuid
    responses = 2.times.map { Thread.new { capture(key: key) } }.map(&:value)
    assert_equal [ "202", "202" ], responses.map(&:code)
    assert_equal 1, responses.map { |response| JSON.parse(response.body).fetch("id") }.uniq.size
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_runs")
    assert_equal 1, scalar("SELECT COUNT(*) FROM solid_queue_jobs")
    conflict = capture(key: key, body: { sourceDigest: "b" * 64 })
    assert_equal "409", conflict.code
    assert_equal "idempotency_conflict", JSON.parse(conflict.body).dig("error", "code")
  end

  test "request validation and authentication cannot enqueue work" do
    cases = [
      [ { headers: { "Authorization" => "" } }, "401" ],
      [ { body: '{"sourceDigest":"a","sourceDigest":"b"}' }, "400" ],
      [ { body: { sourceDigest: @fixture.digest, root: "/tmp" } }, "400" ],
      [ { path: "/admin/source-revisions?root=/tmp" }, "400" ],
      [ { key: "not-a-uuid" }, "400" ],
      [ { headers: { "Content-Type" => "text/plain" } }, "415" ],
      [ { body: "x" * 2049 }, "413" ]
    ]
    cases.each do |arguments, status|
      response = capture(**arguments)
      assert_equal status, response.code, response.body
      assert Knowledge::Contracts.schema("error").valid?(JSON.parse(response.body))
      assert_equal "no-store", response["Cache-Control"]
      assert_not_includes response.body, @environment.fetch("HUB_OPERATOR_TOKEN")
      assert_not_includes response.body, @directory
    end
    assert_equal "404", request("GET", "/admin/runs/#{SecureRandom.uuid}").code
    assert_equal "400", request("GET", "/admin/runs/#{SecureRandom.uuid}?unknown=value").code
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_runs")
    assert_equal 0, scalar("SELECT COUNT(*) FROM solid_queue_jobs")
  end

  test "queue insertion failure rolls back the real capture request" do
    database do |connection|
      connection.execute("CREATE TRIGGER reject_capture BEFORE INSERT ON solid_queue_jobs BEGIN SELECT RAISE(ABORT, 'queue unavailable'); END")
    end
    response = capture
    assert_equal "503", response.code
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_runs")
    assert_equal 0, scalar("SELECT COUNT(*) FROM solid_queue_jobs")
  end

  test "real worker rejects incomplete unsafe and semantically invalid sources" do
    start_worker
    cases = [
      [ "source_not_ready", -> { File.truncate(@fixture.root.join("assets/reference.pdf"), 0) } ],
      [ "source_not_ready", -> { File.unlink(@fixture.root.join("assets/reference.pdf")) } ],
      [ "unsafe_path", lambda {
        File.binwrite(File.join(@directory, "outside"), "private bytes")
        File.unlink(@fixture.root.join("assets/reference.pdf"))
        File.symlink(File.join(@directory, "outside"), @fixture.root.join("assets/reference.pdf"))
      } ],
      [ "invalid_source", lambda {
        @fixture.records["product"] << @fixture.records["product"].first.dup
        @fixture.write!
      } ],
      [ "invalid_source", -> { @fixture.records["translation"].pop; @fixture.write! } ],
      [ "invalid_source", lambda {
        @fixture.records["place"].first["parentId"] = "br"
        @fixture.write!
      } ]
    ]
    cases.each do |code, mutate|
      FileUtils.remove_entry(@fixture.root)
      FileUtils.mkdir_p(@fixture.root)
      @fixture = SourceFixture.new(@fixture.root)
      mutate.call
      run = JSON.parse(capture.body)
      result = wait_for_run(run.fetch("id"))
      assert_equal "failed", result.fetch("status"), result.inspect
      assert_equal code, result.dig("error", "code")
      assert Knowledge::Contracts.schema("run").valid?(result)
      assert result.dig("error", "location", "file").present? if code == "invalid_source"
      assert_nil result["sourceRevision"]
      assert_not_includes JSON.generate(result), @directory
    end
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
    assert_equal 0, scalar("SELECT COUNT(*) FROM solid_queue_failed_executions")
  end

  test "source disappearing after boot is a persisted failure" do
    start_worker
    FileUtils.mv(@fixture.root, File.join(@directory, "removed-source"))
    result = wait_for_run(JSON.parse(capture.body).fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "source_unavailable", result.dig("error", "code")
  end

  test "worker cannot attribute a snapshot to a different code revision" do
    run = JSON.parse(capture.body)
    @environment["HUB_CODE_REVISION"] = "b" * 40
    start_worker
    result = wait_for_run(run.fetch("id"))
    assert_equal "failed", result.fetch("status")
    assert_equal "code_revision_mismatch", result.dig("error", "code")
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
  end

  test "worker registers a verified snapshot finalized before the database commit" do
    manifest = Knowledge::SourceSnapshot.new(source_root: @fixture.root,
      revisions_root: File.join(@environment.fetch("HUB_STATE_ROOT"), "revisions/test"),
      expected_digest: @fixture.digest, capture_id: SecureRandom.uuid).capture!
    assert_equal @fixture.manifest, manifest
    assert_equal 0, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
    run = JSON.parse(capture.body)
    start_worker
    result = wait_for_run(run.fetch("id"))
    assert_equal "succeeded", result.fetch("status")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_source_revisions")
    assert_empty Dir.glob(File.join(@environment.fetch("HUB_STATE_ROOT"), "revisions/test/.capture-*"))
  end
end
