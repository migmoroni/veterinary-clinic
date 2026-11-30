class CaptureSourceJob < ApplicationJob
  def perform(run_id)
    run = KnowledgeRun.find(run_id)
    claimed = run.with_lock do
      next false unless run.status == "queued"
      run.update!(status: "running", started_at: Time.current)
      true
    end
    return unless claimed
    raise Knowledge::Failure.new(:code_revision_mismatch) unless Knowledge::CodeRevision.current == run.code_revision

    hub = Rails.application.config.x.hub
    manifest = Knowledge::SourceSnapshot.new(
      source_root: hub.source_root, revisions_root: hub.revisions_root(Rails.env),
      expected_digest: run.source_digest, capture_id: run.id
    ).capture!
    run.succeed!(manifest)
  rescue Knowledge::Failure => error
    run.fail!(error.code, location: error.location)
  rescue StandardError
    run.fail!("capture_failed") if run&.persisted?
    raise
  end
end
