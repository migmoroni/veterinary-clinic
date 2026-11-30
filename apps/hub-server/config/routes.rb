Rails.application.routes.draw do
  get "/up", to: "health#show"
  namespace :admin do
    resource :status, only: :show, controller: "status"
  end
end
