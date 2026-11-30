Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.active_support.report_deprecations = false
  config.active_record.attributes_for_inspect = [ :id ]
end
