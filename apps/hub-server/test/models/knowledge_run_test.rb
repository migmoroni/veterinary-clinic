require "test_helper"

class KnowledgeRunTest < ActiveSupport::TestCase
  setup do
    @original_revision = ENV["HUB_CODE_REVISION"]
    ENV["HUB_CODE_REVISION"] = "a" * 40
    @digest = SecureRandom.hex(32)
    @run = Knowledge::RequestCapture.call(idempotency_key: SecureRandom.uuid, source_digest: @digest)
    @queue_job = SolidQueue::Job.find_by!(active_job_id: @run.job_id)
  end

  teardown do
    ENV["HUB_CODE_REVISION"] = @original_revision
    @queue_job&.destroy!
    KnowledgeRun.where(id: @run&.id).delete_all
    KnowledgeSourceRevision.where(id: @digest).delete_all
  end

  test "native constraints reject invalid run identities states and missing revisions" do
    assert_raises(ActiveRecord::StatementInvalid) do
      KnowledgeRun.where(id: @run.id).update_all(idempotency_key: "x" * 36)
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      @run.update!(status: "succeeded", finished_at: Time.current)
    end
    @run.reload
    assert_raises(ActiveRecord::InvalidForeignKey) do
      @run.update!(status: "succeeded", started_at: Time.current,
        finished_at: Time.current, source_revision_id: @digest)
    end
    assert_equal "queued", @run.reload.status
  end

  test "an enqueue callback abort rolls back the capture record" do
    callback = -> { throw :abort }
    CaptureSourceJob.before_enqueue(callback)
    before = KnowledgeRun.count
    assert_raises(ActiveJob::EnqueueError) do
      Knowledge::RequestCapture.call(idempotency_key: SecureRandom.uuid, source_digest: @digest)
    end
    assert_equal before, KnowledgeRun.count
    assert_equal 1, SolidQueue::Job.where(active_job_id: @run.job_id).count
  ensure
    CaptureSourceJob.skip_callback(:enqueue, :before, callback)
  end

  test "queue failure produces a controlled terminal result without leaking its exception" do
    SolidQueue::ReadyExecution.where(job_id: @queue_job.id).delete_all
    @queue_job.failed_with(StandardError.new("internal exception detail"))
    @run.reconcile_queue_failure!
    assert_equal "failed", @run.status
    assert_equal "worker_interrupted", @run.error_code
    assert Knowledge::Contracts.schema("run").valid?(JSON.parse(JSON.generate(@run.descriptor)))
    assert_not_includes JSON.generate(@run.descriptor), "internal exception detail"
  end

  test "a delayed queue failure cannot overwrite a committed successful result" do
    stale = KnowledgeRun.find(@run.id)
    @run.update!(status: "running", started_at: Time.current)
    @run.succeed!({ "formatVersion" => 1, "locales" => %w[pt-BR pt-PT gn-PY en-US es-ES fr-FR], "files" => [ { "bytes" => 1 } ] })
    @queue_job.failed_with(StandardError.new("ack failed after commit"))
    stale.reconcile_queue_failure!
    assert_equal "succeeded", stale.status
    assert_nil stale.error_code
    assert_equal @digest, stale.source_revision_id
  end
end
