class KnowledgeBuildJob < ApplicationJob
  def perform(run_id)
    run = KnowledgeRun.find(run_id)
    return unless run.claim!
    raise Knowledge::Failure.new(:code_revision_mismatch) unless Knowledge::CodeRevision.current == run.code_revision
    report = Knowledge::Build.new(run).call
    run.finish_build!(report)
  rescue Knowledge::Failure => error
    record_failure(run, error.code, error.location)
  rescue StandardError
    record_failure(run, "build_failed")
    raise
  end

  private
    def record_failure(run, code, location = nil)
      return unless run&.persisted?
      run.with_lock { run.fail!(code, location: location) if %w[queued running].include?(run.status) }
    end
end
