require "test_helper"

class PipelineProcessTest < ActiveSupport::TestCase
  setup do
    @stage = Pathname.new(Dir.mktmpdir("pipeline-disk-monitor-"))
    @stage.join(".spill").mkdir
    @process = Knowledge::PipelineProcess.new(command: [])
  end

  teardown do
    FileUtils.remove_entry(@stage)
  end

  test "the monitor accepts a scratch file removed after listing" do
    temporary = @stage.join(".spill/input.jsonl")
    temporary.write("fixture\n")

    disappear_during_scan(temporary) { @process.send(:check_disk!, @stage) }
  end

  test "the monitor accepts the scratch directory removed after listing" do
    @stage.join(".spill/input.jsonl").write("fixture\n")

    disappear_during_scan(@stage.join(".spill")) { @process.send(:check_disk!, @stage) }
  end

  test "the monitor accepts a SQLite journal removed by commit during inspection" do
    path = @stage.join(".spill/pt-BR.sqlite3")
    database = SQLite3::Database.new(path.to_s)
    database.execute("PRAGMA journal_mode = DELETE")
    database.execute("CREATE TABLE entries (id INTEGER PRIMARY KEY)")
    database.execute("BEGIN")
    database.execute("INSERT INTO entries VALUES (1)")
    journal = Pathname.new("#{path}-journal")
    assert journal.file?

    disappear_during_scan(journal, removal: -> { database.execute("COMMIT") }) do
      @process.send(:check_disk!, @stage)
    end

    assert_not journal.exist?
    assert_equal [ [ "ok" ] ], database.execute("PRAGMA integrity_check")
    assert_equal [ [ 1 ] ], database.execute("SELECT id FROM entries")
  ensure
    database&.close
  end

  test "an artifact removed after listing is an invalid pipeline result" do
    artifact = @stage.join("pt-BR.sqlite3")
    artifact.write("fixture\n")

    disappear_during_scan(artifact) do
      error = assert_raises(Knowledge::Failure) { @process.send(:check_disk!, @stage) }
      assert_equal "invalid_pipeline_result", error.code
    end
  end

  test "a similarly named directory does not receive scratch permissions" do
    @stage.join(".spill-other").mkdir
    artifact = @stage.join(".spill-other/input.jsonl")
    artifact.write("fixture\n")

    disappear_during_scan(artifact) do
      error = assert_raises(Knowledge::Failure) { @process.send(:check_disk!, @stage) }
      assert_equal "invalid_pipeline_result", error.code
    end
  end

  test "scratch bytes and artifact bytes share the disk limit" do
    @stage.join(".spill/input.jsonl").write("x" * 99)
    @stage.join("pt-BR.sqlite3").write("xx")
    process = Knowledge::PipelineProcess.new(command: [], max_disk: 100)

    error = assert_raises(Knowledge::Failure) { process.send(:check_disk!, @stage) }
    assert_equal "build_resource_limit", error.code
  end

  test "symlinks remain invalid inside and outside scratch" do
    target = @stage.join("pt-BR.sqlite3")
    target.write("fixture\n")

    [ @stage.join("artifact-link"), @stage.join(".spill/input-link") ].each do |link|
      File.symlink(target, link)
      error = assert_raises(Knowledge::Failure) { @process.send(:check_disk!, @stage) }
      assert_equal "invalid_pipeline_result", error.code
      link.unlink
    end
  end

  private
    def disappear_during_scan(path, removal: -> { FileUtils.remove_entry(path) })
      original = Dir.method(:glob)
      removed = false
      Dir.define_singleton_method(:glob) do |*arguments|
        paths = original.call(*arguments)
        if !removed && paths.include?(path.to_s)
          removal.call
          removed = true
        end
        paths
      end

      yield
      assert removed, "the regression must remove the listed path before stat"
    ensure
      Dir.define_singleton_method(:glob, original) if original
    end
end
