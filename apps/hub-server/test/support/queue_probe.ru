require_relative "../../config/environment"
require_relative "queue_probe"

Rails.application.routes.draw do
  get "/up", to: "health#show"
  get "/admin/status", to: "admin/status#show"
  post "/admin/test-probes", to: "queue_probes#create"
  post "/admin/test-aborts", to: "queue_probes#abort_enqueue"
end

run Rails.application
