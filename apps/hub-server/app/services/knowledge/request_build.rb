module Knowledge
  class RequestBuild
    def self.call(idempotency_key:, source_revision_id:, locales:)
      locales = locales.sort
      run = KnowledgeRun.find_by(operation: "build", idempotency_key: idempotency_key)
      return matching!(run, source_revision_id, locales) if run
      source = KnowledgeSourceRevision.find_by(id: source_revision_id)
      raise Failure.new(:source_revision_not_found) unless source
      raise Failure.new(:invalid_request) unless (locales - source.locales).empty?
      revision = CodeRevision.current
      KnowledgeRun.transaction do
        id = SecureRandom.uuid
        job = KnowledgeBuildJob.new(id)
        run = KnowledgeRun.create!(id: id, operation: "build", status: "queued", locales: locales,
          requested_revision: source, source_digest: source.id, code_revision: revision,
          idempotency_key: idempotency_key, job_id: job.job_id)
        raise ActiveJob::EnqueueError unless job.enqueue
      end
      run
    rescue ActiveRecord::RecordNotUnique
      matching!(KnowledgeRun.find_by!(operation: "build", idempotency_key: idempotency_key), source_revision_id, locales)
    end

    def self.matching!(run, source_revision_id, locales)
      raise Failure.new(:idempotency_conflict) unless run.source_digest == source_revision_id && run.locales == locales
      run
    end
    private_class_method :matching!
  end
end
