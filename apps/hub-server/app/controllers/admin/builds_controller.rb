module Admin
  class BuildsController < OperationsController
    def create
      payload = operation_payload("build-request")
      accepted Knowledge::RequestBuild.call(idempotency_key: request.headers.fetch("Idempotency-Key"),
        source_revision_id: payload.fetch("sourceRevisionId"), locales: payload.fetch("locales"))
    end
  end
end
