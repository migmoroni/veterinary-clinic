module Admin
  class StatusController < BaseController
    def show
      ApplicationRecord.connection_pool.with_connection { |connection| connection.select_value("SELECT 1") }
      [ SolidQueue::Job, SolidQueue::ReadyExecution, SolidQueue::ScheduledExecution,
        SolidQueue::Process ].each { |model| model.limit(1).pick(:id) }

      render json: {
        status: "ok", database: "ok",
        queue: { adapter: "solid_queue", storage: "ok" }
      }
    end
  end
end
