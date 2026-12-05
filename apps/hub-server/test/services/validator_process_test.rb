require "test_helper"

class ValidatorProcessTest < ActiveSupport::TestCase
  setup do
    @work = Pathname.new(Dir.mktmpdir("validator-process-contract-"))
    @contract = Knowledge::ValidatorContract.new
    @identity = @contract.identity
  end

  teardown { FileUtils.remove_entry(@work) }

  test "the installed dependency describes its pinned identity and all profiles" do
    result = Knowledge::ValidatorProcess.new.describe(working_directory: @work)
    assert_equal @identity, result.fetch("identity")
    assert_equal @contract.profiles.sort_by { |profile| profile.fetch("profile") }, result.fetch("profiles").sort_by { |profile| profile.fetch("profile") }
    assert_equal 13, result.fetch("profiles").length
  end

  test "missing process dependency is explicit" do
    process = Knowledge::ValidatorProcess.new(command: [ @work.join("missing-python").to_s ])
    assert_failure("validator_unavailable") { process.describe(working_directory: @work) }
  end

  test "missing or changed installed protocol resources fail before source access" do
    source = Rails.root.join("pipeline/.venv/lib/python3.14/site-packages/vet_knowledge/contracts")
    package = @work.join("package")
    package.mkdir
    FileUtils.cp_r(source, package)
    resource = package.join("contracts/validation/request.schema.json")
    resource.write(resource.read + " ")
    assert_failure("validator_identity_mismatch") { Knowledge::ValidatorContract.new(package_root: package) }
    resource.unlink
    assert_failure("validator_unavailable") { Knowledge::ValidatorContract.new(package_root: package) }
  end

  test "bootstrap distinguishes unavailable dependencies from mismatched versions" do
    script = @work.join("src")
    script.mkdir
    launcher = script.join("validate.py")
    FileUtils.cp(Rails.root.join("pipeline/src/validate.py"), launcher)
    lock = Knowledge::ValidatorContract::LOCK.deep_dup
    lock.fetch("dependencies") << { "distribution" => "uninstalled-validator-test", "version" => "0.0.0" }
    @work.join("validator.lock.json").write(JSON.generate(lock))
    process = Knowledge::ValidatorProcess.new(command: [ Rails.root.join("pipeline/.venv/bin/python").to_s, "-I", "-B", launcher.to_s, Process.pid.to_s, "request" ])
    assert_failure("validator_unavailable") { process.describe(working_directory: @work) }
    lock.fetch("dependencies").pop
    lock.fetch("dependencies").first["version"] = "0.0.0"
    @work.join("validator.lock.json").write(JSON.generate(lock))
    assert_failure("validator_identity_mismatch") { process.describe(working_directory: @work) }
  end

  test "wrong installed identity never becomes a valid response" do
    result = described
    result.fetch("identity")["sourceTreeDigest"] = "f" * 64
    assert_failure("validator_identity_mismatch") { fake(result).describe(working_directory: @work) }
  end

  test "all invocation status and exit code pairs are enforced" do
    { "invocation_error" => [ 2, "validator_invocation_failed", "invocation.invalid" ],
      "internal_error" => [ 3, "validator_failed", "internal.failure" ],
      "identity_mismatch" => [ 4, "validator_identity_mismatch", "identity.mismatch" ] }.each do |status, (exit_code, failure, diagnostic)|
      result = { "protocolVersion" => 1, "status" => status, "identity" => @identity,
        "error" => { "code" => diagnostic, "file" => ".", "pointer" => "", "message" => "Falha controlada" } }
      assert_failure(failure) { fake(result, exit_code: exit_code).describe(working_directory: @work) }
      assert_failure("invalid_validator_result") { fake(result, exit_code: 0).describe(working_directory: @work) }
    end
  end

  test "invalid source reports preserve complete diagnostics and are persisted atomically" do
    diagnostic = { "code" => "schema.invalid", "file" => "knowledge/domain/editorial/a/_entity.json",
      "pointer" => "/data", "message" => "Registro inválido", "line" => 7, "column" => 2, "relatedId" => "entry-a" }
    result = { "protocolVersion" => 1, "status" => "invalid", "identity" => @identity,
      "report" => { "mode" => "authoring", "entities" => 1, "selected" => 0, "diagnostics" => [ diagnostic ], "truncated" => false } }
    actual = fake(result, exit_code: 1).authoring(root: @work.join("knowledge"), working_directory: @work)
    assert_equal result, actual
    assert_equal result, JSON.parse(@work.join("validator-result.json").read)
    assert_empty Dir[@work.join(".validator-result-*")]
  end

  test "missing output, duplicate keys, invalid Unicode, extra bytes and exit mismatch fail" do
    [ "", '{"status":"valid","status":"invalid"}', "\xff".b, JSON.generate(described) + "{}", "[]" ].each do |output|
      assert_failure("invalid_validator_result") { raw(output).describe(working_directory: @work) }
    end
    assert_failure("invalid_validator_result") { fake(described, exit_code: 1).describe(working_directory: @work) }
    truncated = JSON.generate(described).byteslice(0, 100)
    assert_failure("invalid_validator_result") { raw(truncated).describe(working_directory: @work) }
    assert_not @work.join("validator-result.json").exist?
  end

  test "failure preserves an existing complete report and action types cannot be interchanged" do
    report = @work.join("validator-result.json")
    report.write("previous complete result\n")
    assert_failure("invalid_validator_result") { raw("{}").describe(working_directory: @work) }
    assert_equal "previous complete result\n", report.read
    assert_failure("invalid_validator_result") { fake(described).authoring(root: @work.join("knowledge"), working_directory: @work) }
  end

  test "timeout and cancellation terminate the process group and reap the child" do
    program = "STDIN.read; child = fork { sleep 30 }; File.write(ARGV.fetch(0), [Process.pid, child].join(',')); sleep 30"
    pids = @work.join("pids")
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", program, pids.to_s ], timeout_seconds: 0.3)
    assert_failure("validator_timeout") { process.describe(working_directory: @work) }
    assert_dead(pids)
    pids.unlink
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", program, pids.to_s ])
    assert_failure("validator_cancelled") { process.describe(working_directory: @work) { !pids.exist? } }
    assert_dead(pids)
  end

  test "stdout and stderr have separate enforced limits" do
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.read; STDOUT.write('x' * 4097)" ], max_stdout: 4096)
    assert_failure("validator_resource_limit") { process.describe(working_directory: @work) }
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.read; STDERR.write('x' * 4097)" ], max_stderr: 4096)
    assert_failure("validator_resource_limit") { process.describe(working_directory: @work) }
  end

  test "RSS and CPU resource termination are explicit failures" do
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.read; sleep 5" ], max_rss: 1)
    assert_failure("validator_resource_limit") { process.describe(working_directory: @work) }
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.read; Process.kill('XCPU',Process.pid)" ])
    assert_failure("validator_resource_limit") { process.describe(working_directory: @work) }
  end

  test "the kernel protection stops the validator after abrupt worker death" do
    pid_file = @work.join("orphan-pid")
    worker = fork do
      Process.setpgrp
      reader, writer = IO.pipe
      child = Process.spawn(Rails.root.join("pipeline/.venv/bin/python").to_s, "-I", "-B",
        Rails.root.join("pipeline/src/validate.py").to_s, Process.pid.to_s, "request",
        in: reader, out: File::NULL, err: File::NULL)
      reader.close
      pid_file.write(child.to_s)
      sleep 30
      writer.close
    end
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    sleep 0.01 until pid_file.exist? || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
    assert pid_file.file?
    Process.kill("KILL", worker)
    Process.wait(worker)
    assert_dead(pid_file)
  ensure
    if worker
      begin
        Process.kill("KILL", -worker)
      rescue Errno::ESRCH
        nil
      end
      begin
        Process.wait(worker)
      rescue Errno::ECHILD
        nil
      end
    end
  end

  test "signals and an early closed stdin do not masquerade as source errors" do
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "Process.kill('KILL', Process.pid)" ])
    assert_failure("invalid_validator_result") { process.describe(working_directory: @work) }
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.close; exit 0" ])
    ids = Array.new(10000) { |index| "id-#{index}" }
    assert_failure("invalid_validator_result") { process.publication(root: @work.join("knowledge"), ids: ids, locale: "pt-BR", working_directory: @work) }
  end

  test "one hundred thousand IDs of maximum length use stdin and remain complete" do
    ids = Array.new(100000) { |index| "entry-#{index.to_s.rjust(6, '0')}-" + "x" * 187 }
    assert_equal 200, ids.first.length
    program = "require 'json'; request = JSON.parse(STDIN.read); abort unless request.fetch('ids').length == 100000 && request.fetch('ids').all? { |id| id.length == 200 }; STDOUT.write(ARGV.fetch(0))"
    report = { "mode" => "publication", "entities" => 100000, "selected" => 100000, "diagnostics" => [], "truncated" => false }
    result = { "protocolVersion" => 1, "status" => "valid", "identity" => @identity, "report" => report }
    process = Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", program, JSON.generate(result) ])
    assert_equal result, process.publication(root: @work.join("knowledge"), ids: ids, locale: "pt-BR", working_directory: @work)
  end

  test "process environment excludes secrets and does not import from the working directory" do
    @work.join("vet_knowledge.py").write("raise RuntimeError('untrusted cwd')\n")
    result = Knowledge::ValidatorProcess.new.describe(working_directory: @work)
    assert_equal @identity, result.fetch("identity")
    program = "abort if ENV.keys.any? { |key| key.start_with?('HUB_') || key == 'SECRET_KEY_BASE' || key == 'PYTHONPATH' }; STDIN.read; STDOUT.write(ARGV.fetch(0))"
    assert_equal described, Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", program, JSON.generate(described) ]).describe(working_directory: @work)
  end

  private
    def described
      { "protocolVersion" => 1, "status" => "described", "identity" => @identity.deep_dup, "profiles" => @contract.profiles.deep_dup }
    end

    def fake(result, exit_code: 0)
      raw(JSON.generate(result), exit_code: exit_code)
    end

    def raw(output, exit_code: 0)
      Knowledge::ValidatorProcess.new(command: [ RbConfig.ruby, "-e", "STDIN.read; STDOUT.binmode; STDOUT.write([ARGV.fetch(0)].pack('H*')); exit Integer(ARGV.fetch(1))", output.unpack1("H*"), exit_code.to_s ])
    end

    def assert_failure(code)
      error = assert_raises(Knowledge::Failure) { yield }
      assert_equal code, error.code
    end

    def assert_dead(path)
      assert path.file?
      pids = path.read.split(",").map(&:to_i)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
      while pids.any? { |pid| running?(pid) } && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
        sleep 0.01
      end
      pids.each { |pid| assert_not running?(pid), "supervised child #{pid} remains running" }
    end

    def running?(pid)
        status = Pathname.new("/proc/#{pid}/stat")
        status.exist? && status.read.split[2] != "Z"
    rescue Errno::ENOENT
      false
    end
end
