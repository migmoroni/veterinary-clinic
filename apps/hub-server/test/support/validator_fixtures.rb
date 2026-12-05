module ValidatorFixtures
  DIRECTORY = Rails.root.join("pipeline/.artifacts/validator")
  LOCK = JSON.parse(Rails.root.join("pipeline/validator-fixtures.lock.json").read).freeze

  def extract_validator_fixture(name, destination)
    record = LOCK.fetch(name)
    archive = DIRECTORY.join(record.fetch("filename"))
    assert archive.file?, "prepare the pinned local validator fixtures before running this gate"
    assert_equal record.fetch("bytes"), archive.size
    assert_equal record.fetch("sha256"), Digest::SHA256.file(archive).hexdigest
    output, error, status = Open3.capture3(Rails.root.join("pipeline/.venv/bin/python").to_s,
      "-I", "-B", "-m", "zipfile", "-e", archive.to_s, destination.to_s)
    assert status.success?, "fixture extraction failed: #{output} #{error}"
  end

  def isolated_validator_process
    # This audit is test-only. The worker executes the trusted launcher directly.
    script = <<~PYTHON
      import os, runpy, sys
      forbidden = os.path.realpath(sys.argv.pop(1))
      launcher = sys.argv.pop(1)
      def audit(event, args):
          if event.startswith('socket.'):
              raise PermissionError('network forbidden in conformance test')
          if event in ('open', 'os.listdir', 'os.scandir') and args and isinstance(args[0], (str, bytes)):
              path = os.path.realpath(os.fsdecode(args[0]))
              if path == forbidden or path.startswith(forbidden + '/'):
                  raise PermissionError('data checkout forbidden in conformance test')
      sys.addaudithook(audit)
      sys.argv = [launcher, str(os.getppid()), 'request']
      runpy.run_path(launcher, run_name='__main__')
    PYTHON
    Knowledge::ValidatorProcess.new(command: [ Rails.root.join("pipeline/.venv/bin/python").to_s,
      "-I", "-B", "-c", script, Rails.root.join("../../../veterinary-clinic-data").cleanpath.to_s,
      Rails.root.join("pipeline/src/validate.py").to_s ])
  end
end
