require_relative "boot"
require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "rails/test_unit/railtie"
require_relative "../lib/hub/configuration"

Bundler.require(*Rails.groups)

module HubServer
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = true
    config.autoload_lib(ignore: %w[tasks])

    hub = Hub::Configuration.new(env: ENV, repository_root: File.expand_path("../../..", __dir__))
    hub.prepare_directories!(Rails.env)
    config.x.hub = hub
    config.secret_key_base = hub.secret_key_base
    config.paths["log"] = hub.state_root.join("log", "#{Rails.env}.log").to_s
    config.paths.add "tmp", with: hub.state_root.join("tmp", Rails.env).to_s
    config.paths["tmp/cache"] = hub.state_root.join("tmp", Rails.env, "cache").to_s
    config.paths["tmp/pids"] = hub.state_root.join("tmp", Rails.env, "pids").to_s
    config.consider_all_requests_local = false
    config.action_dispatch.show_exceptions = :all
    config.log_level = :info
    config.log_tags = [ :request_id ]
    config.cache_store = :null_store
    config.public_file_server.enabled = false
    config.hosts = [ "localhost", "127.0.0.1", "[::1]" ]

    config.active_job.queue_adapter = :solid_queue
    config.solid_queue.connects_to = nil
    config.solid_queue.use_skip_locked = false
    config.active_record.migration_error = false
    config.active_record.dump_schema_after_migration = false
    config.active_record.maintain_test_schema = false
    config.generators do |generators|
      generators.orm :active_record, migration: false
      generators.system_tests = nil
    end
  end
end
