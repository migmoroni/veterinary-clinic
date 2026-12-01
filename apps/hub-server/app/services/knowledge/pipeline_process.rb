module Knowledge
  class PipelineProcess
    LIMITS = Contracts::DOCUMENTS.fetch("pipeline-request").fetch("properties").fetch("limits")
      .fetch("properties").transform_values { |property| property.fetch("const") }.freeze
    MAX_OUTPUT = 64 * 1024

    def initialize(command: default_command, timeout_seconds: LIMITS.fetch("timeoutSeconds"),
      max_output: MAX_OUTPUT, max_disk: LIMITS.fetch("totalBytes"))
      @command = command
      @timeout_seconds = timeout_seconds
      @max_output = max_output
      @max_disk = max_disk
    end

    def call(payload)
      status = nil
      Contracts.validate!("pipeline-request", payload, code: :invalid_pipeline_result)
      input = JSON.generate(payload)
      raise Failure.new(:invalid_pipeline_result) if input.bytesize > 16384
      stage = Pathname.new(payload.fetch("stagingRoot"))
      stdin_read, stdin_write = IO.pipe
      stdout_read, stdout_write = IO.pipe
      stderr_read, stderr_write = IO.pipe
      streams = [ stdin_read, stdin_write, stdout_read, stdout_write, stderr_read, stderr_write ]
      environment = { "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "TMPDIR" => stage.to_s }
      pid = Process.spawn(environment, *@command, in: stdin_read, out: stdout_write, err: stderr_write,
        unsetenv_others: true, close_others: true, chdir: stage, pgroup: true,
        rlimit_as: [ LIMITS.fetch("addressSpaceBytes") ] * 2,
        rlimit_fsize: [ LIMITS.fetch("fileBytes") ] * 2,
        rlimit_cpu: [ LIMITS.fetch("timeoutSeconds") ] * 2, rlimit_core: 0)
      [ stdin_read, stdout_write, stderr_write ].each(&:close)
      readers = [ stdout_read, stderr_read ]
      output = "".b
      output_size = 0
      deadline = monotonic + @timeout_seconds
      next_check = 0
      loop do
        raise Failure.new(:build_timeout) if monotonic >= deadline
        if monotonic >= next_check
          raise Failure.new(:build_cancelled) if block_given? && !yield
          check_disk!(stage)
          next_check = monotonic + 0.25
        end
        ready = IO.select(readers, stdin_write.closed? ? [] : [ stdin_write ], nil, 0.05)
        if ready
          ready[0].each do |stream|
            bytes = stream.read_nonblock(4096, exception: false)
            if bytes.nil?
              readers.delete(stream)
              stream.close
            elsif bytes.is_a?(String)
              output_size += bytes.bytesize
              raise Failure.new(:build_resource_limit) if output_size > @max_output
              output << bytes if stream == stdout_read
            end
          end
          if ready[1].any?
            written = stdin_write.write_nonblock(input, exception: false)
            input = input.byteslice(written..) if written.is_a?(Integer)
            stdin_write.close if input.empty?
          end
        end
        status ||= Process.waitpid2(pid, Process::WNOHANG)&.last
        break if status && readers.empty?
      end
      check_disk!(stage)
      decode!(output, status)
    rescue Errno::ENOENT, Errno::EACCES, Errno::ENOEXEC
      raise Failure.new(:pipeline_unavailable)
    rescue Errno::EPIPE
      raise Failure.new(:build_failed)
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

    private
      def default_command
        [ Rails.root.join("pipeline/.venv/bin/python").to_s, "-I", "-B", Rails.root.join("pipeline/src/build.py").to_s ]
      end

      def monotonic
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      def check_disk!(stage)
        bytes = 0
        Dir.glob(stage.join("**/*"), File::FNM_DOTMATCH).each do |path|
          stat = File.lstat(path)
          raise Failure.new(:invalid_pipeline_result) unless stat.file? || stat.directory?
          bytes += stat.size if stat.file?
          raise Failure.new(:build_resource_limit) if bytes > @max_disk
        rescue Errno::ENOENT
          scratch = stage.join(".spill").to_s
          raise Failure.new(:invalid_pipeline_result) unless path == scratch || path.start_with?(scratch + "/")
        end
      end

      def decode!(output, status)
        if status.signaled?
          code = [ Signal.list.fetch("XCPU"), Signal.list.fetch("XFSZ") ].include?(status.termsig) ? :build_resource_limit : :build_failed
          raise Failure.new(code)
        end
        begin
          result = Contracts.validate!("pipeline-result", Contracts.parse(output), code: :invalid_pipeline_result)
        rescue Failure
          raise Failure.new(:invalid_pipeline_result)
        end
        if status.exitstatus == 1 && result.fetch("ok") == false
          raise Failure.new(result.fetch("error"))
        end
        raise Failure.new(:invalid_pipeline_result) unless status.success? && result.fetch("ok")
        result.fetch("report")
      end
  end
end
