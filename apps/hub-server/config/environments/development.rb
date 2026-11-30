Rails.application.configure do
  config.enable_reloading = true
  config.eager_load = false
  config.active_support.deprecation = :log
  config.action_controller.raise_on_missing_callback_actions = true
end
