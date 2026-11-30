class KnowledgeRun < ApplicationRecord
  serialize :error_location, coder: JSON, type: Hash
  belongs_to :source_revision, class_name: "KnowledgeSourceRevision", optional: true
  attr_readonly :id, :operation, :idempotency_key, :source_digest, :code_revision, :job_id

  def succeed!(manifest)
    transaction do
      revision = KnowledgeSourceRevision.create_or_find_by!(id: source_digest) do |record|
        record.format_version = manifest.fetch("formatVersion")
        record.file_count = manifest.fetch("files").length
        record.total_bytes = manifest.fetch("files").sum { |entry| entry.fetch("bytes") }
        record.locales = manifest.fetch("locales")
      end
      update!(status: "succeeded", source_revision: revision, finished_at: Time.current)
    end
  end

  def fail!(code, location: nil)
    update!(status: "failed", error_code: code, error_location: location, finished_at: Time.current)
  end

  def reconcile_queue_failure!
    with_lock do
      next unless %w[queued running].include?(status)
      failed = SolidQueue::FailedExecution.joins(:job).where(solid_queue_jobs: { active_job_id: job_id }).exists?
      fail!("worker_interrupted") if failed
    end
  end

  def descriptor
    {
      id: id, operation: operation, status: status, sourceDigest: source_digest,
      codeRevision: code_revision, createdAt: created_at.iso8601(6),
      startedAt: started_at&.iso8601(6), finishedAt: finished_at&.iso8601(6),
      error: error_code && Knowledge::Failure.new(error_code, location: error_location.presence).as_json,
      sourceRevision: source_revision&.descriptor
    }
  end
end
