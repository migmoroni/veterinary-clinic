require "net/http"
require "socket"
require "sqlite3"

module HubProcesses
  private
    def capture(key: SecureRandom.uuid, body: { sourceDigest: @fixture.digest }, path: "/admin/source-revisions", headers: {})
      request("POST", path, body: body, headers: { "Idempotency-Key" => key }.merge(headers))
    end

    def lookup(id)
      response = request("GET", "/admin/runs/#{id}")
      assert_equal "200", response.code, response.body
      JSON.parse(response.body)
    end

    def wait_for_run(id)
      result = nil
      wait_until("operation did not finish") do
        result = lookup(id)
        %w[succeeded failed].include?(result.fetch("status"))
      end
      result
    end

    def request(method, path, body: nil, headers: {})
      uri = URI("http://127.0.0.1:#{@port}#{path}")
      message = method == "POST" ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
      message["Authorization"] = "Bearer #{@environment.fetch('HUB_OPERATOR_TOKEN')}"
      message["Content-Type"] = "application/json"
      headers.each { |key, value| message[key] = value }
      message.body = body.is_a?(String) ? body : JSON.generate(body) if body
      Net::HTTP.start(uri.host, uri.port, nil, open_timeout: 1, read_timeout: 3) { |http| http.request(message) }
    end

    def start_web
      @port = TCPServer.open("127.0.0.1", 0) { |socket| socket.addr[1] }
      @environment["PORT"] = @port.to_s
      @web_pid = spawn_process("web", RbConfig.ruby, "bin/rails", "server")
      wait_until("web did not boot") do
        request("GET", "/up").code == "200"
      rescue Errno::ECONNREFUSED, EOFError, Net::ReadTimeout
        false
      end
    end

    def start_worker
      @worker_pid = spawn_process("worker", RbConfig.ruby, "bin/jobs")
      wait_until("worker did not boot") { scalar("SELECT COUNT(*) FROM solid_queue_processes") > 0 }
      @worker_pid
    end

    def database
      connection = SQLite3::Database.new(File.join(@environment.fetch("HUB_STATE_ROOT"), "db/test.sqlite3"))
      connection.busy_timeout = 5000
      yield connection
    ensure
      connection&.close
    end

    def scalar(sql)
      database { |connection| connection.get_first_value(sql) }
    end

    def spawn_process(name, *command)
      pid = Process.spawn(@environment, *command, chdir: Rails.root, pgroup: true,
        out: [ File.join(@directory, "#{name}.log"), "a" ], err: :out)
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
      until yield
        logs = Dir.glob(File.join(@directory, "*.log")).map { |path| File.readlines(path).last(35).join }.join("\n")
        flunk "#{message}\n#{logs}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.05
      end
    end
end
