module Admin
  class SourceRevisionsController < OperationsController
    def create
      payload = operation_payload("capture-request")
      accepted Knowledge::RequestCapture.call(idempotency_key: request.headers.fetch("Idempotency-Key"),
        source_digest: payload.fetch("sourceDigest"))
    end
  end
end
