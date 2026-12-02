require "test_helper"
require "sqlite3"
require_relative "../support/build_fixture"

class KnowledgeBuildJobTest < ActiveSupport::TestCase
  setup do
    @directory = Dir.mktmpdir("hub-build-job-")
    @fixture = BuildFixture.new(@directory)
    @revision_env = ENV["HUB_CODE_REVISION"]
    ENV["HUB_CODE_REVISION"] = "a" * 40
    @hub = Rails.application.config.x.hub
    manifest = Knowledge::SourceSnapshot.new(source_root: @fixture.root,
      revisions_root: @hub.revisions_root(Rails.env), expected_digest: @fixture.digest,
      capture_id: SecureRandom.uuid).capture!
    @revision = KnowledgeSourceRevision.create!(id: @fixture.digest, format_version: 1,
      file_count: manifest.fetch("files").size, total_bytes: manifest.fetch("files").sum { |file| file.fetch("bytes") },
      locales: manifest.fetch("locales"))
    @run = Knowledge::RequestBuild.call(idempotency_key: SecureRandom.uuid,
      source_revision_id: @revision.id, locales: %w[pt-BR en-US])
  end

  teardown do
    ENV["HUB_CODE_REVISION"] = @revision_env
    SolidQueue::Job.where(active_job_id: @run&.job_id).destroy_all
    KnowledgeRun.where(id: @run&.id).delete_all
    KnowledgeRelease.where(source_revision_id: @fixture.digest).delete_all if defined?(KnowledgeRelease)
    KnowledgeSourceRevision.where(id: @fixture.digest).delete_all
    paths = [ @directory, @hub.revisions_root(Rails.env).join(@fixture.digest) ]
    paths << @hub.releases_root(Rails.env).join(@run.id) if @run && @hub.respond_to?(:releases_root)
    paths.each do |path|
      next unless File.exist?(path)
      FileUtils.chmod_R(0o700, path)
      FileUtils.remove_entry(path)
    end
  end

  test "the job creates a validated release and repeating it preserves files and result" do
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal "succeeded", @run.reload.status, @run.error_code
    assert_equal @run.id, @run.release_id
    descriptor = JSON.parse(JSON.generate(@run.descriptor))
    assert Knowledge::Contracts.schema("run").valid?(descriptor)
    assert_equal "validated", descriptor.dig("release", "status")
    artifacts = descriptor.fetch("release").fetch("artifacts")
    assert_equal %w[en-US pt-BR], artifacts.map { |artifact| artifact.fetch("locale") }
    files = artifacts.map { |artifact| @hub.releases_root(Rails.env).join(@run.id, artifact.fetch("path")) }
    times = files.map { |path| File.mtime(path) }
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal 1, KnowledgeRelease.where(id: @run.id).count
    assert_equal times, files.map { |path| File.mtime(path) }
    assert_equal artifacts, @run.reload.release.artifacts
  end

  test "an enqueue abort rolls back both run and queue job" do
    callback = -> { throw :abort }
    KnowledgeBuildJob.before_enqueue(callback)
    before = KnowledgeRun.count
    assert_raises(ActiveJob::EnqueueError) do
      Knowledge::RequestBuild.call(idempotency_key: SecureRandom.uuid,
        source_revision_id: @revision.id, locales: [ "pt-BR" ])
    end
    assert_equal before, KnowledgeRun.count
  ensure
    KnowledgeBuildJob.skip_callback(:enqueue, :before, callback)
  end

  test "a wrong code revision persists failure without generating a release" do
    ENV["HUB_CODE_REVISION"] = "b" * 40
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal "failed", @run.reload.status
    assert_equal "code_revision_mismatch", @run.error_code
    assert_nil @run.release_id
  end

  test "a snapshot modified after capture is never used as a valid build source" do
    file = @hub.revisions_root(Rails.env).join(@fixture.digest, "records/product.json")
    File.chmod(0o600, file)
    File.binwrite(file, "[]")
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal "failed", @run.reload.status
    assert_equal "invalid_source", @run.error_code
    assert_nil @run.release_id
    assert_not @hub.releases_root(Rails.env).join(@run.id).exist?
  end

  test "a crash after the first file leaves no release or staging" do
    assert_build_failure "build_failed", "STDIN.read; File.binwrite('en-US.sqlite3', 'partial'); Process.kill('KILL', Process.pid)"
  end

  test "timeout kills and reaps the process group including descendants" do
    code = "STDIN.read; child = fork { sleep 30 }; File.write('pids.json', JSON.generate([Process.pid, child])); sleep 30"
    @run.claim!
    stages = @hub.releases_root(Rails.env)
    marker = File.join(@directory, "pids.json")
    code = code.sub("'pids.json'", marker.dump)
    process = pipeline_process(code, timeout_seconds: 0.5)
    error = assert_raises(Knowledge::Failure) { Knowledge::Build.new(@run, process: process).call }
    assert_equal "build_timeout", error.code
    JSON.parse(File.read(marker)).each do |pid|
      path = "/proc/#{pid}/stat"
      state = begin
        File.read(path).split.fetch(2)
      rescue Errno::ENOENT, Errno::ESRCH
        nil
      end
      assert state.nil? || state == "Z", "process #{pid} survived timeout"
    end
    assert_empty Dir.glob(stages.join(".build-*-*"))
    assert_nil @run.reload.release_id
  end

  test "cancellation terminates the child and rejects the operation" do
    @run.claim!
    stage = Pathname.new(Dir.mktmpdir("pipeline-cancellation-", @directory))
    process = pipeline_process("STDIN.read; sleep 30")
    error = assert_raises(Knowledge::Failure) { process.call(process_payload(stage)) { false } }
    assert_equal "build_cancelled", error.code
    assert_nil @run.reload.release_id
  end

  test "structured SQL errors unexpected exits and oversized output are controlled" do
    assert_build_failure "build_sql_error", "STDIN.read; puts JSON.generate(protocolVersion: 1, ok: false, error: 'build_sql_error'); exit 1"
    assert_build_failure "invalid_pipeline_result", "STDIN.read; puts JSON.generate(protocolVersion: 1, ok: false, error: 'build_sql_error')"
    assert_build_failure "invalid_pipeline_result", "STDIN.read; puts 'unstructured secret detail'; exit 7"
    assert_build_failure "build_resource_limit", "STDIN.read; STDOUT.write('x' * 70000)"
    assert_build_failure "build_resource_limit", "STDIN.read; File.binwrite('oversized', 'x' * 101); exit 2", max_disk: 100
  end

  test "the child inherits resource bounds and does not receive operator credentials" do
    marker = File.join(@directory, "environment.json")
    code = "STDIN.read; File.write(#{marker.dump}, JSON.generate(env: ENV.to_h, memory: Process.getrlimit(:AS), file: Process.getrlimit(:FSIZE), cpu: Process.getrlimit(:CPU), core: Process.getrlimit(:CORE))); puts JSON.generate(protocolVersion: 1, ok: false, error: 'build_failed'); exit 1"
    assert_build_failure "build_failed", code
    data = JSON.parse(File.read(marker))
    assert_equal [ 4294967296, 4294967296 ], data.fetch("memory")
    assert_equal [ 2147483648, 2147483648 ], data.fetch("file")
    assert_equal [ 600, 600 ], data.fetch("cpu")
    assert_equal [ 0, 0 ], data.fetch("core")
    assert_empty data.fetch("env").keys.grep(/HUB_|SECRET|BUNDLE|GEM/)
  end

  test "missing runtime and malformed or tampered artifacts never become releases" do
    @run.claim!
    missing = Knowledge::PipelineProcess.new(command: [ File.join(@directory, "missing-python") ])
    error = assert_raises(Knowledge::Failure) { Knowledge::Build.new(@run, process: missing).call }
    assert_equal "pipeline_unavailable", error.code
    mutations = [
      ->(_payload, report) { report["codeRevision"] = "b" * 40 },
      ->(_payload, report) { report["artifacts"].pop },
      lambda { |payload, report|
        artifact = report.fetch("artifacts").first
        path = File.join(payload.fetch("stagingRoot"), artifact.fetch("path"))
        SQLite3::Database.new(path) { |database| database.execute("DROP INDEX products_manufacturer") }
        artifact["bytes"] = File.size(path)
        artifact["sha256"] = Digest::SHA256.file(path).hexdigest
      },
      lambda { |payload, report|
        artifact = report.fetch("artifacts").first
        path = File.join(payload.fetch("stagingRoot"), artifact.fetch("path"))
        SQLite3::Database.new(path) { |database| database.execute("UPDATE entities SET summary='altered content'") }
        artifact["sha256"] = Digest::SHA256.file(path).hexdigest
        artifact["bytes"] = File.size(path)
      }
    ]
    mutations.each do |mutate|
      implementation = Class.new(Knowledge::PipelineProcess) do
        define_method(:call) do |payload, &active|
          report = super(payload, &active)
          mutate.call(payload, report)
          report
        end
      end
      error = assert_raises(Knowledge::Failure) { Knowledge::Build.new(@run, process: implementation.new).call }
      assert_equal "invalid_pipeline_result", error.code
      assert_nil @run.reload.release_id
      assert_not @hub.releases_root(Rails.env).join(@run.id).exist?
      assert_empty Dir.glob(@hub.releases_root(Rails.env).join(".build-*-*"))
    end
  end

  test "a stale partial stage is removed under the global build lock" do
    stage = Dir.mktmpdir(".build-#{SecureRandom.uuid}-", @hub.releases_root(Rails.env))
    File.binwrite(File.join(stage, "en-US.sqlite3"), "partial")
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal "succeeded", @run.reload.status
    assert_not File.exist?(stage)
  end

  test "native constraints bind a build result to its revision code locales and identity" do
    assert_raises(ActiveRecord::StatementInvalid) do
      @run.update!(status: "succeeded", source_revision_id: @revision.id,
        started_at: Time.current, finished_at: Time.current)
    end
    @run.reload
    KnowledgeBuildJob.perform_now(@run.id)
    assert_equal "succeeded", @run.reload.status
    assert_raises(ActiveRecord::InvalidForeignKey) do
      KnowledgeRun.where(id: @run.id).update_all(code_revision: "b" * 40)
    end
    assert_raises(ActiveRecord::InvalidForeignKey) do
      KnowledgeRun.where(id: @run.id).update_all(locales: [ "pt-BR" ])
    end
    assert_raises(ActiveRecord::ReadOnlyRecord) { @run.release.update!(report: {}) }
  end

  test "the global file lock prevents another worker from starting a build" do
    @run.claim!
    lock = File.open(@hub.releases_root(Rails.env).join(".build.lock"), "a+")
    lock.flock(File::LOCK_EX)
    entered = Queue.new
    thread = Thread.new do
      entered << true
      Knowledge::Build.new(KnowledgeRun.find(@run.id)).call
    end
    entered.pop
    sleep 0.15
    assert thread.alive?
    assert_empty Dir.glob(@hub.releases_root(Rails.env).join(".build-*-*"))
    lock.flock(File::LOCK_UN)
    report = thread.value
    assert_equal @run.id, report.fetch("releaseId")
  ensure
    lock&.close
    thread&.join
  end

  test "closed files without an operational commit never imply a successful release" do
    @run.claim!
    Knowledge::Build.new(@run).call
    assert @hub.releases_root(Rails.env).join(@run.id, "report.json").exist?
    assert_nil KnowledgeRelease.find_by(id: @run.id)
    queue_job = SolidQueue::Job.find_by!(active_job_id: @run.job_id)
    SolidQueue::ReadyExecution.where(job_id: queue_job.id).delete_all
    queue_job.failed_with(StandardError.new("interrupted before operational commit"))
    @run.reconcile_queue_failure!
    assert_equal "failed", @run.status
    assert_equal "worker_interrupted", @run.error_code
    KnowledgeBuildJob.perform_now(@run.id)
    assert_nil @run.reload.release_id
    assert_nil KnowledgeRelease.find_by(id: @run.id)
  end

  private
    def pipeline_process(code, **options)
      Knowledge::PipelineProcess.new(command: [ RbConfig.ruby, "-rjson", "-e", code ], **options)
    end

    def process_payload(stage)
      {
        "protocolVersion" => 1, "releaseId" => @run.id, "sourceRevisionId" => @run.source_digest,
        "codeRevision" => @run.code_revision, "locales" => @run.locales,
        "revisionRoot" => @hub.revisions_root(Rails.env).join(@fixture.digest).to_s,
        "stagingRoot" => stage.to_s, "parentPid" => Process.pid, "limits" => Knowledge::PipelineProcess::LIMITS,
        "editorialDigest" => "f" * 64
      }
    end

    def assert_build_failure(code, script, **options)
      @run.claim!
      error = assert_raises(Knowledge::Failure) do
        Knowledge::Build.new(@run, process: pipeline_process(script, **options)).call
      end
      assert_equal code, error.code
      assert_not_includes error.message, "secret detail"
      assert_nil @run.reload.release_id
      assert_not @hub.releases_root(Rails.env).join(@run.id).exist?
      assert_empty Dir.glob(@hub.releases_root(Rails.env).join(".build-*-*"))
    end
end
