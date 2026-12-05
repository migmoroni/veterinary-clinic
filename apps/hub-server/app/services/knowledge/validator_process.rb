module Knowledge
  class ValidatorProcess
    LIMITS = ValidatorContract::LIMITS

    attr_reader :peak_rss_bytes

    def initialize(command: nil, contract: ValidatorContract.new,
      timeout_seconds: LIMITS.fetch("timeoutSeconds"), max_stdout: LIMITS.fetch("stdoutBytes"),
      max_stderr: LIMITS.fetch("stderrBytes"), max_rss: LIMITS.fetch("rssBytes"))
      @command = command || [ Rails.root.join("pipeline/.venv/bin/python").to_s, "-I", "-B",
        Rails.root.join("pipeline/src/validate.py").to_s, Process.pid.to_s, "request" ]
      @contract, @timeout_seconds = contract, timeout_seconds
      @max_stdout, @max_stderr, @max_rss = max_stdout, max_stderr, max_rss
      @peak_rss_bytes = 0
    end

    def describe(working_directory:, &continuing)
      invoke({ "protocolVersion" => 1, "action" => "describe" }, working_directory, &continuing)
    end

    def authoring(root:, working_directory:, &continuing)
      invoke(request(root, "authoring"), working_directory, &continuing)
    end

    def publication(root:, ids:, locale:, working_directory:, media_inventory: nil, &continuing)
      payload = request(root, "publication").merge("ids" => ids, "locale" => locale)
      payload["mediaInventory"] = media_inventory if media_inventory
      invoke(payload, working_directory, &continuing)
    end

    private
      def request(root, mode)
        { "protocolVersion" => 1, "action" => "validate", "root" => root.to_s,
          "mode" => mode, "expectedIdentity" => @contract.identity }
      end

      def invoke(payload, working_directory)
        @peak_rss_bytes = 0
        @contract.validate_request!(payload)
        input = JSON.generate(payload)
        raise Failure.new(:validator_resource_limit) if input.bytesize > LIMITS.fetch("stdinBytes")
        work = Pathname.new(working_directory).expand_path
        check_work!(work, payload)
        command = @command.dup
        command.concat([ "--output-root", work.to_s ]) if payload.key?("mediaInventory")
        stdin_read, stdin_write = IO.pipe
        stdout_read, stdout_write = IO.pipe
        stderr_read, stderr_write = IO.pipe
        streams = [ stdin_read, stdin_write, stdout_read, stdout_write, stderr_read, stderr_write ]
        environment = { "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "TMPDIR" => work.to_s }
        pid = Process.spawn(environment, *command, in: stdin_read, out: stdout_write, err: stderr_write,
          unsetenv_others: true, close_others: true, chdir: work, pgroup: true,
          rlimit_as: [ LIMITS.fetch("addressSpaceBytes") ] * 2,
          rlimit_fsize: [ 512 * 1024 * 1024 ] * 2,
          rlimit_cpu: [ LIMITS.fetch("timeoutSeconds") ] * 2, rlimit_core: 0)
        [ stdin_read, stdout_write, stderr_write ].each(&:close)
        readers = [ stdout_read, stderr_read ]
        output = "".b
        stdout_bytes = stderr_bytes = offset = 0
        status = nil
        deadline = monotonic + @timeout_seconds
        loop do
          raise Failure.new(:validator_timeout) if monotonic >= deadline
          raise Failure.new(:validator_cancelled) if block_given? && !yield
          check_rss!(pid)
          readable, writable = IO.select(readers, stdin_write.closed? ? [] : [ stdin_write ], nil, 0.05)
          Array(readable).each do |stream|
            bytes = stream.read_nonblock(65536, exception: false)
            if bytes.nil?
              readers.delete(stream)
              stream.close
            elsif bytes.is_a?(String)
              if stream == stdout_read
                stdout_bytes += bytes.bytesize
                raise Failure.new(:validator_resource_limit) if stdout_bytes > @max_stdout
                output << bytes
              else
                stderr_bytes += bytes.bytesize
                raise Failure.new(:validator_resource_limit) if stderr_bytes > @max_stderr
              end
            end
          end
          if Array(writable).any?
            begin
              written = stdin_write.write_nonblock(input.byteslice(offset, 65536), exception: false)
              offset += written if written.is_a?(Integer)
              stdin_write.close if offset == input.bytesize
            rescue Errno::EPIPE
              stdin_write.close
            end
          end
          status ||= Process.waitpid2(pid, Process::WNOHANG)&.last
          break if status && readers.empty?
        end
        if status.signaled? && [ Signal.list.fetch("XCPU"), Signal.list.fetch("XFSZ") ].include?(status.termsig)
          raise Failure.new(:validator_resource_limit)
        end
        raise Failure.new(:invalid_validator_result) unless status.exited? && offset == input.bytesize
        response = @contract.validate_response!(parse_response(output), status)
        if payload.fetch("action") == "describe"
          raise Failure.new(:invalid_validator_result) unless response.fetch("status") == "described"
        else
          unless %w[valid invalid].include?(response.fetch("status"))
            raise Failure.new(:invalid_validator_result)
          end
          unless response.fetch("report").fetch("mode") == payload.fetch("mode")
            raise Failure.new(:invalid_validator_result)
          end
          if payload.fetch("mode") == "publication" && response.fetch("report").fetch("selected") != payload.fetch("ids").length
            raise Failure.new(:invalid_validator_result)
          end
          persist!(work, response)
        end
        response
      rescue Errno::ENOENT, Errno::EACCES, Errno::ENOEXEC
        raise Failure.new(:validator_unavailable)
      ensure
        streams&.each { |stream| stream.close unless stream.closed? }
        if pid
          begin
            Process.kill("KILL", -pid)
          rescue Errno::ESRCH
            nil
          end
          begin
            Process.wait(pid) unless status
          rescue Errno::ECHILD
            nil
          end
        end
      end

      def check_work!(work, payload)
        unless work.directory? && work.realpath == work && File.stat(work).uid == Process.euid && (File.stat(work).mode & 0o077).zero?
          raise Failure.new(:unsafe_path)
        end
        return unless payload.key?("root")
        base = Pathname.new(payload.fetch("root")).parent
        %w[knowledge knowledge-test knowledge-taxonomies].each do |name|
          protected = base.join(name)
          raise Failure.new(:unsafe_path) if work.ascend.include?(protected)
        end
      end

      def parse_response(bytes)
        Contracts.parse(bytes)
      rescue Failure
        raise Failure.new(:invalid_validator_result)
      end

      def persist!(work, response)
        temporary = work.join(".validator-result-#{SecureRandom.hex(16)}")
        File.open(temporary, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |file|
          file.write(JSON.generate(response) + "\n")
          file.flush
          file.fsync
        end
        File.rename(temporary, work.join("validator-result.json"))
        File.open(work, File::RDONLY | File::NOFOLLOW) { |directory| directory.fsync }
      ensure
        File.unlink(temporary) if temporary&.file?
      end

      def check_rss!(pid)
        @peak_rss_bytes = [ @peak_rss_bytes, rss_bytes(Process.pid) + rss_bytes(pid) ].max
        raise Failure.new(:validator_resource_limit) if @peak_rss_bytes > @max_rss
      end

      def rss_bytes(pid)
        text = File.read("/proc/#{pid}/status")
        rss = text[/^VmRSS:\s+(\d+)\s+kB$/, 1]
        rss ? Integer(rss) * 1024 : 0
      rescue Errno::ENOENT
        0
      end

      def monotonic
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
  end
end
