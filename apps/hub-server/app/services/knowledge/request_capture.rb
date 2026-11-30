module Knowledge
  class RequestCapture
    def self.call(idempotency_key:, source_digest:)
      run = KnowledgeRun.find_by(operation: "source_capture", idempotency_key: idempotency_key)
      return matching!(run, source_digest) if run

      revision = CodeRevision.current

      KnowledgeRun.transaction do
        id = SecureRandom.uuid
        job = CaptureSourceJob.new(id)
        run = KnowledgeRun.create!(id: id, operation: "source_capture", status: "queued",
          idempotency_key: idempotency_key, source_digest: source_digest, code_revision: revision, job_id: job.job_id)
        raise ActiveJob::EnqueueError unless job.enqueue
      end
      run
    rescue ActiveRecord::RecordNotUnique
      matching!(KnowledgeRun.find_by!(operation: "source_capture", idempotency_key: idempotency_key), source_digest)
    end

    def self.matching!(run, source_digest)
      raise Failure.new(:idempotency_conflict) unless run.source_digest == source_digest
      run
    end
    private_class_method :matching!
  end
end
