Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.active_support.deprecation = :stderr
  config.action_controller.allow_forgery_protection = false
  config.action_controller.raise_on_missing_callback_actions = true
end
