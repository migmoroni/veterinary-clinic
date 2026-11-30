raise "Queue probe is test-only" unless Rails.env.test?

class QueueProbeReceipt < ApplicationRecord
end

class QueueProbeJob < ApplicationJob
  def perform(receipt_id)
    QueueProbeReceipt.find(receipt_id).update!(state: "done", worker_pid: Process.pid)
  end
end

class AbortedQueueProbeJob < ApplicationJob
  before_enqueue { throw :abort }

  def perform
    raise "Aborted job must not run"
  end
end

class QueueProbesController < Admin::BaseController
  def create
    ApplicationRecord.transaction do
      QueueProbeReceipt.create!(id: params.require(:id), state: "pending")
      raise ActiveJob::EnqueueError unless QueueProbeJob.perform_later(params[:id])
    end
    render json: { status: "queued" }, status: :accepted
  end

  def abort_enqueue
    ApplicationRecord.transaction do
      QueueProbeReceipt.create!(id: params.require(:id), state: "pending")
      raise ActiveJob::EnqueueError unless AbortedQueueProbeJob.perform_later
    end
    render json: { status: "queued" }, status: :accepted
  end
end
