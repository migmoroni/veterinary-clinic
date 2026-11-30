require "active_job/enqueuing"

module Admin
  class BaseController < ApplicationController
    before_action :prevent_caching
    before_action :authenticate_operator

    rescue_from ActiveRecord::ConnectionNotEstablished,
      ActiveRecord::ConnectionTimeoutError,
      ActiveRecord::StatementInvalid,
      ActiveRecord::NoDatabaseError,
      SolidQueue::Job::EnqueueError,
      ActiveJob::EnqueueError, with: :storage_unavailable

    private
      def prevent_caching
        response.headers["Cache-Control"] = "no-store"
      end

      def authenticate_operator
        return if Rails.application.config.x.hub.authenticated?(request.authorization)

        response.headers["WWW-Authenticate"] = "Bearer"
        render json: {
          error: { code: "unauthorized", message: "Credencial do operador inválida." }
        }, status: :unauthorized
      end

      def storage_unavailable(error)
        Rails.logger.error("storage_unavailable #{error.class.name}")
        render json: {
          error: { code: "storage_unavailable", message: "Armazenamento operacional indisponível." }
        }, status: :service_unavailable
      end
  end
end
