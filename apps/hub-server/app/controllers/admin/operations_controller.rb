module Admin
  class OperationsController < BaseController
    rescue_from Knowledge::Failure, with: :operation_failed

    private
      def operation_payload(schema)
        raise Knowledge::Failure.new(:invalid_request) unless request.query_string.empty?
        raise Knowledge::Failure.new(:unsupported_media_type) unless request.media_type == "application/json"
        bytes = request.body.read(2049).to_s
        raise Knowledge::Failure.new(:request_too_large) if bytes.bytesize > 2048
        key = request.headers["Idempotency-Key"]
        unless key.is_a?(String) && /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/.match?(key)
          raise Knowledge::Failure.new(:invalid_request)
        end
        Knowledge::Contracts.validate!(schema, Knowledge::Contracts.parse(bytes), code: :invalid_request)
      end

      def accepted(run)
        response.headers["Location"] = "/admin/runs/#{run.id}"
        render json: run.descriptor, status: :accepted
      end

      def operation_failed(error)
        status = case error.code
        when "idempotency_conflict" then :conflict
        when "source_revision_not_found" then :not_found
        when "code_revision_unavailable" then :service_unavailable
        when "unsupported_media_type" then :unsupported_media_type
        when "request_too_large" then :content_too_large
        else :bad_request
        end
        failure = status == :bad_request ? Knowledge::Failure.new(:invalid_request) : error
        render json: { error: failure.as_json }, status: status
      end
  end
end
