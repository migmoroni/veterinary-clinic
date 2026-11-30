module Admin
  class ReleasesController < BaseController
    def show
      unless request.query_string.empty?
        return render json: { error: Knowledge::Failure.new(:invalid_request).as_json }, status: :bad_request
      end
      release = KnowledgeRelease.find_by(id: params[:id])
      unless release
        return render json: { error: Knowledge::Failure.new(:release_not_found).as_json }, status: :not_found
      end
      render json: release.descriptor
    end
  end
end
