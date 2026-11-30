module Admin
  class RunsController < BaseController
    def show
      unless request.query_string.empty?
        return render json: { error: Knowledge::Failure.new(:invalid_request).as_json }, status: :bad_request
      end
      run = KnowledgeRun.find_by(id: params[:id])
      unless run
        return render json: { error: { code: "run_not_found", message: "Execução não encontrada." } }, status: :not_found
      end
      run.reconcile_queue_failure!
      render json: run.descriptor
    end
  end
end
