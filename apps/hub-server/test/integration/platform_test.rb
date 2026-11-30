require "test_helper"

class PlatformTest < ActionDispatch::IntegrationTest
  test "public health is available without authentication" do
    get "/up"
    assert_response :ok
    assert_equal({ "status" => "ok" }, response.parsed_body)
  end

  test "authenticated status checks operational database and persistent queue" do
    get "/admin/status", headers: operator_headers
    assert_response :ok
    assert_equal(
      { "status" => "ok", "database" => "ok",
        "queue" => { "adapter" => "solid_queue", "storage" => "ok" } },
      response.parsed_body
    )
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_no_secrets response.body
  end

  test "missing incorrect and malformed credentials are refused" do
    [ nil, "Bearer #{'0' * 64}", "Basic #{ENV.fetch("HUB_OPERATOR_TOKEN")}",
      "Bearer short", "Bearer #{ENV.fetch("HUB_OPERATOR_TOKEN")} trailing" ].each do |authorization|
      get "/admin/status", headers: { "Authorization" => authorization }.compact
      assert_response :unauthorized
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")
      assert_equal "Bearer", response.headers["WWW-Authenticate"]
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_no_secrets response.body
    end
  end

  test "query parameters cannot authenticate an operator" do
    get "/admin/status", params: { token: ENV.fetch("HUB_OPERATOR_TOKEN") }
    assert_response :unauthorized
    assert_no_secrets response.body
    assert_not_includes File.read(Rails.application.config.paths["log"].first),
      ENV.fetch("HUB_OPERATOR_TOKEN")
  end

  test "queue storage failure gives 503 while public health remains available" do
    connection = ActiveRecord::Base.connection
    connection.rename_table :solid_queue_jobs, :unavailable_queue_jobs
    get "/admin/status", headers: operator_headers
    assert_response :service_unavailable
    assert_equal "storage_unavailable", response.parsed_body.dig("error", "code")
    assert_no_secrets response.body
    get "/up"
    assert_response :ok
  ensure
    connection&.rename_table :unavailable_queue_jobs, :solid_queue_jobs
  end

  test "connection failure gives a sanitized unavailable response" do
    original = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(original.merge(database: "/proc/hub-unavailable/db.sqlite3"))
    get "/admin/status", headers: operator_headers
    assert_response :service_unavailable
    assert_equal "storage_unavailable", response.parsed_body.dig("error", "code")
    assert_no_secrets response.body
    assert_not_includes response.body, "/proc"
  ensure
    ActiveRecord::Base.establish_connection(original) if original
  end

  test "jobs and application records share a transaction and persistent adapter" do
    assert_equal :solid_queue, Rails.application.config.active_job.queue_adapter
    assert_instance_of ActiveJob::QueueAdapters::SolidQueueAdapter, ApplicationJob.queue_adapter
    assert_same ApplicationRecord.connection_pool, SolidQueue::Record.connection_pool
    assert_equal false, ApplicationJob.enqueue_after_transaction_commit
  end

  test "canonical queue schema enforces foreign keys" do
    assert_raises ActiveRecord::InvalidForeignKey do
      ActiveRecord::Base.connection.execute(<<~SQL)
        INSERT INTO solid_queue_ready_executions (job_id, queue_name, priority, created_at)
        VALUES (-1, 'default', 0, CURRENT_TIMESTAMP)
      SQL
    end
  end

  test "database initialization refuses an existing schema without changing it" do
    before_tables = ActiveRecord::Base.connection.tables.sort
    output, error, status = rails_command("hub:db:init")
    assert_not status.success?
    assert_includes output + error, "banco vazio"
    assert_equal before_tables, ActiveRecord::Base.connection.tables.sort
  end

  test "invalid configuration prevents boot without leaking secret values" do
    output, error, status = rails_command("runner", "puts 'BOOTED'", env: { "HUB_OPERATOR_TOKEN" => nil })
    assert_not status.success?
    assert_includes output + error, "HUB_OPERATOR_TOKEN"
    assert_not_includes output, "BOOTED"
    assert_no_secrets output + error
  end

  test "configuration rejects absent relative overlapping and repository roots" do
    invalid_roots = [
      { "HUB_SOURCE_ROOT" => "relative" },
      { "HUB_SOURCE_ROOT" => "/" },
      { "HUB_SOURCE_ROOT" => File.join(ENV.fetch("HUB_SOURCE_ROOT"), "absent") },
      { "HUB_SOURCE_ROOT" => ENV.fetch("HUB_STATE_ROOT") },
      { "HUB_SOURCE_ROOT" => File.dirname(ENV.fetch("HUB_STATE_ROOT")) },
      { "HUB_STATE_ROOT" => Rails.root.to_s }
    ]
    invalid_roots.each do |overrides|
      assert_raises(Hub::Configuration::Error) { configuration(overrides) }
    end
  end

  test "symlinks cannot bypass separation from source or repository" do
    Dir.mktmpdir("hub-config-") do |directory|
      File.symlink(ENV.fetch("HUB_SOURCE_ROOT"), File.join(directory, "linked-source"))
      File.symlink(Rails.root, File.join(directory, "linked-repo"))
      [ "linked-source", "linked-repo" ].each do |name|
        assert_raises(Hub::Configuration::Error) do
          configuration("HUB_STATE_ROOT" => File.join(directory, name))
        end
      end
    end
  end

  test "weak credentials are rejected and configuration inspection conceals secrets" do
    [ "short", "z" * 64, "" ].each do |token|
      assert_raises(Hub::Configuration::Error) { configuration("HUB_OPERATOR_TOKEN" => token) }
    end
    assert_raises(Hub::Configuration::Error) { configuration("SECRET_KEY_BASE" => "short") }
    assert_no_secrets Rails.application.config.x.hub.inspect
  end

  test "operational subdirectories cannot redirect writes through symlinks" do
    Dir.mktmpdir("hub-config-") do |directory|
      File.symlink(Rails.root, File.join(directory, "log"))
      configured = configuration("HUB_STATE_ROOT" => directory)
      assert_raises(Hub::Configuration::Error) { configured.prepare_directories!("test") }
    end
  end

  private
    def configuration(overrides)
      Hub::Configuration.new(env: ENV.to_h.merge(overrides), repository_root: Rails.root.join("../..").realpath)
    end

    def assert_no_secrets(body)
      %w[HUB_OPERATOR_TOKEN SECRET_KEY_BASE HUB_SOURCE_ROOT HUB_STATE_ROOT].each do |key|
        assert_not_includes body, ENV.fetch(key)
      end
    end
end
