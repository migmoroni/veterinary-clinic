require "test_helper"
require_relative "../support/scale_fixture"
require_relative "../support/hub_processes"
require_relative "../support/build_measurements"

class ScaleBuildTest < ActiveSupport::TestCase
  include HubProcesses
  RSS_BUDGET = 1024**3

  setup do
    @directory = Dir.mktmpdir("hub-scale-")
    @environment = { "RAILS_ENV" => "test", "HUB_CODE_REVISION" => "a" * 40,
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32), "SECRET_KEY_BASE" => SecureRandom.hex(64) }
    @processes = []
    @report_path = File.join(Dir.tmpdir, "knowledge-scale-#{SecureRandom.uuid}.json")
    @report = { "cpu" => File.read("/proc/cpuinfo")[/^model name\s*:\s*(.+)$/, 1],
      "samplingMilliseconds" => 100,
      "logicalCpus" => Etc.nprocessors, "memTotal" => File.read("/proc/meminfo").lines.first.strip,
      "filesystem" => Open3.capture3("df", "-B1", "-T", @directory).first.lines.last&.strip, "operations" => [] }
    @fixture = ScaleFixture.new(@environment.fetch("HUB_SOURCE_ROOT"))
    @report["sourceBytesByKind"] = @fixture.manifest.fetch("files").group_by { |entry| entry.fetch("kind") }
      .transform_values { |entries| entries.sum { |entry| entry.fetch("bytes") } }
    @report["sourceAllocatedBytes"] = [ "source.json", *@fixture.file_kinds.keys ].sum { |path| File.stat(@fixture.root.join(path)).blocks * 512 }
    output, error, status = rails_command("hub:db:init", env: @environment)
    assert status.success?, output + error
    start_web
    start_worker
  end

  teardown do
    @processes&.reverse_each { |pid| stop_process(pid) }
    File.write(@report_path, JSON.pretty_generate(@report) + "\n") if @report_path && @report
    puts "Scale report: #{@report_path}"
    FileUtils.chmod_R(0o700, @directory)
    FileUtils.remove_entry(@directory)
  end

  test "one and six locale builds process GiB files within aggregate RSS and keep status responsive" do
    sizes = @report.fetch("sourceBytesByKind")
    assert_operator sizes.fetch("document"), :>=, 1024**3
    assert_operator sizes.fetch("asset"), :>=, 1024**3
    captured = measured_run("capture", capture)
    assert_equal "succeeded", captured.fetch("status"), captured.inspect
    revisions = File.join(@environment.fetch("HUB_STATE_ROOT"), "revisions/test")
    assert_equal [ @fixture.digest ], Dir.children(revisions).reject { |name| name.start_with?(".") }
    [ [ "pt-BR" ], SourceFixture::LOCALES ].each do |locales|
      response = request("POST", "/admin/builds", body: { sourceRevisionId: @fixture.digest, locales: locales },
        headers: { "Idempotency-Key" => SecureRandom.uuid })
      result = measured_run("build-#{locales.size}", response)
      assert_equal "succeeded", result.fetch("status"), result.inspect
      assert @report.fetch("operations").last.fetch("pythonObserved"), "Python must be measured with the worker"
      release = result.fetch("release")
      assert_equal locales.sort, release.fetch("locales")
      release.fetch("artifacts").each do |artifact|
        file = File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test", release.fetch("id"), artifact.fetch("path"))
        assert_equal artifact.fetch("sha256"), Digest::SHA256.file(file).hexdigest
        SQLite3::Database.new(file, readonly: true) do |db|
          assert_equal "ok", db.get_first_value("PRAGMA integrity_check")
          assert_empty db.execute("PRAGMA foreign_key_check")
          assert_equal ScaleFixture::SECTION_COUNT, db.get_first_value("SELECT COUNT(*) FROM documents")
          assert_equal ScaleFixture::SECTION_COUNT * ScaleFixture::DOCUMENT_BYTES, db.get_first_value("SELECT SUM(length(CAST(markdown AS BLOB))) FROM documents")
          assert_equal ScaleFixture::ASSET_COUNT, db.get_first_value("SELECT COUNT(*) FROM assets")
          assert_equal ScaleFixture::ASSET_COUNT * 2, db.get_first_value("SELECT COUNT(*) FROM media")
          assert_equal 1024**3, db.get_first_value("SELECT SUM(bytes) FROM assets")
        end
      end
      objects = File.join(@environment.fetch("HUB_STATE_ROOT"), "objects/test")
      assert_equal ScaleFixture::ASSET_COUNT, Dir.children(objects).size
      assert_equal 1024**3, Dir.children(objects).sum { |name| File.size(File.join(objects, name)) }
    end
    assert_equal 2, scalar("SELECT COUNT(*) FROM knowledge_releases")
  end

  private
    def measured_run(name, response)
      assert_equal "202", response.code, response.body
      id = JSON.parse(response.body).fetch("id")
      measurement = BuildMeasurements.new(worker: @worker_pid, web: @web_pid, state: @environment.fetch("HUB_STATE_ROOT"))
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      requests = 0
      slowest = 0
      result = nil
      loop do
        before = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        status = request("GET", "/admin/status")
        assert_equal "200", status.code, status.body
        slowest = [ slowest, Process.clock_gettime(Process::CLOCK_MONOTONIC) - before ].max
        requests += 1
        result = lookup(id)
        assert_operator measurement.result.fetch("workerPeakRssBytes"), :<=, RSS_BUDGET
        break if %w[succeeded failed].include?(result.fetch("status"))
        flunk "Scale operation exceeded 630s: #{name}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) - started > 630
        sleep 0.25
      end
      assert_operator requests, :>, 2
      result
    ensure
      if measurement
        @report.fetch("operations") << measurement.stop.merge("operation" => name, "runId" => id,
          "seconds" => (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3),
          "statusRequests" => requests, "slowestStatusSeconds" => slowest.round(3))
      end
    end
end
