require "test_helper"
require "net/http"
require "socket"
require "sqlite3"

class PersistentQueueTest < ActiveSupport::TestCase
  setup do
    @directory = Dir.mktmpdir("hub-queue-processes-")
    @environment = {
      "RAILS_ENV" => "test",
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32),
      "SECRET_KEY_BASE" => SecureRandom.hex(64)
    }
    @processes = []
    @database = File.join(@environment.fetch("HUB_STATE_ROOT"), "db/test.sqlite3")
    output, error, status = rails_command("hub:db:init", env: @environment)
    assert status.success?, output + error
    with_database do |database|
      database.execute(<<~SQL)
        CREATE TABLE queue_probe_receipts (
          id TEXT PRIMARY KEY NOT NULL,
          state TEXT NOT NULL CHECK (state IN ('pending', 'done')),
          worker_pid INTEGER
        )
      SQL
    end
  end

  teardown do
    @processes&.reverse_each { |pid| stop_process(pid) }
    FileUtils.remove_entry(@directory) if @directory && File.directory?(@directory)
  end

  test "queued job survives a web restart and then runs in a separate real worker" do
    start_web
    first_web = @web_pid
    receipt_id = SecureRandom.uuid
    response = request("/admin/test-probes", id: receipt_id)
    assert_equal "202", response.code
    assert_equal "pending", receipt(receipt_id)["state"]
    assert_equal 1, database_scalar("SELECT COUNT(*) FROM solid_queue_jobs")
    assert_equal 0, database_scalar("SELECT COUNT(*) FROM solid_queue_processes")

    stop_process(first_web)
    start_web
    assert_not_equal first_web, @web_pid
    assert_equal "200", request("/admin/status").code
    assert_equal "pending", receipt(receipt_id)["state"]
    assert_equal 1, database_scalar("SELECT COUNT(*) FROM solid_queue_ready_executions")

    spawn_process("worker", RbConfig.ruby, "test/support/queue_worker.rb")
    wait_until("worker did not execute the persisted job") { receipt(receipt_id)["state"] == "done" }
    performed_by = receipt(receipt_id)["worker_pid"]
    assert_not_includes [ Process.pid, first_web, @web_pid ], performed_by
    assert performed_by.positive?
    wait_until("queue did not acknowledge job completion") do
      database_scalar("SELECT COUNT(*) FROM solid_queue_ready_executions") == 0 &&
        database_scalar("SELECT COUNT(*) FROM solid_queue_claimed_executions") == 0
    end
    assert_equal 0, database_scalar("SELECT COUNT(*) FROM solid_queue_failed_executions")
  end

  test "actual queue insertion failure rolls back the operation and cannot return 202" do
    with_database do |database|
      database.execute(<<~SQL)
        CREATE TRIGGER reject_test_enqueue BEFORE INSERT ON solid_queue_jobs
        BEGIN SELECT RAISE(ABORT, 'queue unavailable'); END
      SQL
    end
    start_web
    receipt_id = SecureRandom.uuid
    response = request("/admin/test-probes", id: receipt_id)
    assert_equal "503", response.code
    assert_equal "storage_unavailable", JSON.parse(response.body).dig("error", "code")
    assert_nil receipt(receipt_id)
    assert_equal 0, database_scalar("SELECT COUNT(*) FROM solid_queue_jobs")
    assert_not_includes response.body, "queue unavailable"
    assert_not_includes response.body, @environment.fetch("HUB_OPERATOR_TOKEN")
  end

  test "an aborted enqueue rolls back the operation and cannot return 202" do
    start_web
    receipt_id = SecureRandom.uuid
    response = request("/admin/test-aborts", id: receipt_id)
    assert_equal "503", response.code
    assert_equal "storage_unavailable", JSON.parse(response.body).dig("error", "code")
    assert_nil receipt(receipt_id)
    assert_equal 0, database_scalar("SELECT COUNT(*) FROM solid_queue_jobs")
  end

  private
    def with_database
      database = SQLite3::Database.new(@database)
      database.busy_timeout = 5000
      database.results_as_hash = true
      yield database
    ensure
      database&.close
    end

    def database_scalar(sql)
      with_database { |database| database.get_first_value(sql) }
    end

    def receipt(id)
      with_database { |database| database.get_first_row("SELECT * FROM queue_probe_receipts WHERE id = ?", [ id ]) }
    end

    def start_web
      @port = TCPServer.open("127.0.0.1", 0) { |socket| socket.addr[1] }
      @environment["PORT"] = @port.to_s
      @web_pid = spawn_process(
        "web", RbConfig.ruby, "bin/rails", "server", "--config", "test/support/queue_probe.ru"
      )
      wait_until("web did not boot") do
        request("/up").code == "200"
      rescue Errno::ECONNREFUSED, EOFError, Net::ReadTimeout
        false
      end
    end

    def request(path, id: nil)
      uri = URI("http://127.0.0.1:#{@port}#{path}")
      message = id ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
      message["Authorization"] = "Bearer #{@environment.fetch("HUB_OPERATOR_TOKEN")}"
      if id
        message["Content-Type"] = "application/json"
        message.body = JSON.generate(id: id)
      end
      Net::HTTP.start(uri.host, uri.port, nil, open_timeout: 1, read_timeout: 2) do |http|
        http.request(message)
      end
    end

    def spawn_process(name, *command)
      pid = Process.spawn(
        @environment, *command, chdir: Rails.root, pgroup: true,
        out: [ File.join(@directory, "#{name}.log"), "a" ], err: :out
      )
      @processes << pid
      pid
    end

    def stop_process(pid)
      return unless @processes.include?(pid)
      Process.kill("TERM", -pid)
      Timeout.timeout(10) { Process.wait(pid) }
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    rescue Timeout::Error
      Process.kill("KILL", -pid)
      Process.wait(pid)
    ensure
      @processes.delete(pid)
    end

    def wait_until(message)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 20
      loop do
        return if yield
        if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          logs = Dir.glob(File.join(@directory, "*.log")).map { |file| File.readlines(file).last(60).join }
          flunk "#{message}\n#{logs.join("\n")}"
        end
        sleep 0.05
      end
    end
end
