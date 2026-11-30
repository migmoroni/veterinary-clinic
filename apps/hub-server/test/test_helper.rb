require "tmpdir"
require "fileutils"
require "securerandom"
require "open3"

ENV["RAILS_ENV"] = "test"
test_root = Dir.mktmpdir("hub-server-tests-")
ENV["HUB_SOURCE_ROOT"] = FileUtils.mkdir_p(File.join(test_root, "source")).first
ENV["HUB_STATE_ROOT"] = FileUtils.mkdir_p(File.join(test_root, "state")).first
ENV["HUB_OPERATOR_TOKEN"] = SecureRandom.hex(32)
ENV["SECRET_KEY_BASE"] = SecureRandom.hex(64)

at_exit { FileUtils.remove_entry(test_root) if File.directory?(test_root) }

require_relative "../config/environment"
require "rails/test_help"

Rails.application.load_tasks
Rake::Task["hub:db:init"].invoke

class ActiveSupport::TestCase
  self.use_transactional_tests = false

  def operator_headers
    { "Authorization" => "Bearer #{ENV.fetch("HUB_OPERATOR_TOKEN")}" }
  end

  def rails_command(*arguments, env: {})
    Open3.capture3(env, RbConfig.ruby, "bin/rails", *arguments, chdir: Rails.root)
  end
end

class ActionDispatch::IntegrationTest
  setup { host! "localhost" }
end
