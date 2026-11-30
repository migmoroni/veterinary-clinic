module Admin
  class SourceRevisionsController < BaseController
    def create
      return render_failure("invalid_request", :bad_request) unless request.query_string.empty?
      return render_failure("unsupported_media_type", :unsupported_media_type) unless request.media_type == "application/json"
      bytes = request.body.read(2049)
      return render_failure("request_too_large", :content_too_large) if bytes.bytesize > 2048

      payload = Knowledge::Contracts.parse(bytes)
      Knowledge::Contracts.validate!("capture-request", payload, code: :invalid_request)
      key = request.headers["Idempotency-Key"]
      unless key.is_a?(String) && /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/.match?(key)
        return render_failure("invalid_request", :bad_request)
      end
      run = Knowledge::RequestCapture.call(idempotency_key: key, source_digest: payload.fetch("sourceDigest"))
      response.headers["Location"] = "/admin/runs/#{run.id}"
      render json: run.descriptor, status: :accepted
    rescue Knowledge::Failure => error
      status = case error.code
      when "idempotency_conflict" then :conflict
      when "code_revision_unavailable" then :service_unavailable
      else :bad_request
      end
      code = status == :bad_request ? "invalid_request" : error.code
      render_failure(code, status)
    end

    private
      def render_failure(code, status)
        message = case code
        when "unsupported_media_type" then "Content-Type deve ser application/json."
        when "request_too_large" then "O corpo da requisição excede 2 KiB."
        else Knowledge::Failure::MESSAGES.fetch(code)
        end
        render json: { error: { code: code, message: message } }, status: status
      end
  end
end
