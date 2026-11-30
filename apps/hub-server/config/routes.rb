Rails.application.routes.draw do
  get "/up", to: "health#show"
  namespace :admin do
    resource :status, only: :show, controller: "status"
    resources :source_revisions, only: :create, path: "source-revisions"
    resources :runs, only: :show
    resources :builds, only: :create
    resources :releases, only: :show
  end
end
