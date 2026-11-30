class KnowledgeRun < ApplicationRecord
  serialize :error_location, coder: JSON, type: Hash
  serialize :locales, coder: JSON
  belongs_to :source_revision, class_name: "KnowledgeSourceRevision", optional: true
  belongs_to :requested_revision, class_name: "KnowledgeSourceRevision", optional: true
  belongs_to :release, class_name: "KnowledgeRelease", optional: true
  attr_readonly :id, :operation, :idempotency_key, :source_digest, :code_revision, :job_id, :locales, :requested_revision_id

  def claim!
    with_lock do
      next false unless status == "queued"
      update!(status: "running", started_at: Time.current)
      true
    end
  end

  def finish_build!(report)
    with_lock do
      raise Knowledge::Failure.new(:build_cancelled) unless status == "running"
      result = KnowledgeRelease.create!(id: id, source_revision_id: requested_revision_id,
        code_revision: code_revision, locales: locales, report: report)
      update!(status: "succeeded", release: result, source_revision_id: requested_revision_id, finished_at: Time.current)
    end
  end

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
      sourceRevision: source_revision&.descriptor, locales: locales, release: release&.descriptor
    }
  end
end
