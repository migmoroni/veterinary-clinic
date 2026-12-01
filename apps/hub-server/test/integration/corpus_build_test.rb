require "test_helper"
require_relative "../support/corpus_fixture"
require_relative "../support/hub_processes"

class CorpusBuildTest < ActiveSupport::TestCase
  include HubProcesses

  setup do
    @directory = Dir.mktmpdir("hub-corpus-")
    @environment = { "RAILS_ENV" => "test", "HUB_CODE_REVISION" => "a" * 40,
      "HUB_SOURCE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "source")).first,
      "HUB_STATE_ROOT" => FileUtils.mkdir_p(File.join(@directory, "state")).first,
      "HUB_OPERATOR_TOKEN" => SecureRandom.hex(32), "SECRET_KEY_BASE" => SecureRandom.hex(64) }
    @fixture = CorpusFixture.new(@environment.fetch("HUB_SOURCE_ROOT"))
    @processes = []
    output, error, status = rails_command("hub:db:init", env: @environment)
    assert status.success?, output + error
    start_web
    start_worker
  end

  teardown do
    @processes&.reverse_each { |pid| stop_process(pid) }
    FileUtils.chmod_R(0o700, @directory)
    FileUtils.remove_entry(@directory)
  end

  test "every domain and all six locales preserve source coverage in native SQLite" do
    source = Knowledge::SourceAudit.new(root: @fixture.root).call
    assert_equal 11, source.fetch("rows").fetch("taxonomy")
    result = wait_for_run(JSON.parse(capture.body).fetch("id"))
    assert_equal "succeeded", result.fetch("status"), result.inspect
    release = build_all
    assert_equal SourceFixture::LOCALES.sort, release.fetch("locales")
    release.fetch("artifacts").each do |artifact|
      SQLite3::Database.new(artifact_path(release, artifact), readonly: true) do |db|
        assert_equal "ok", db.get_first_value("PRAGMA integrity_check")
        assert_empty db.execute("PRAGMA foreign_key_check")
        assert_equal 27, db.get_first_value("SELECT COUNT(*) FROM sqlite_schema WHERE type='table'")
        { "products" => "product", "manufacturers" => "manufacturer", "active_ingredients" => "active_ingredient",
          "conditions" => "condition", "life_profiles" => "life", "places" => "place", "protocols" => "protocol",
          "taxonomies" => "taxonomy", "terms" => "term", "sections" => "section", "documents" => "section",
          "entity_terms" => "association", "life_metrics" => "life_metric", "media" => "media" }.each do |table, kind|
          assert_equal source.fetch("rows").fetch(kind), db.get_first_value("SELECT COUNT(*) FROM #{table}"), table
        end
        assert_equal 3, db.get_first_value("SELECT COUNT(*) FROM assets")
        assert_equal 2, db.get_first_value("SELECT COUNT(*) FROM ingredient_denomination_standards")
        assert_equal 1, db.get_first_value("SELECT COUNT(*) FROM protocol_doses")
        assert_equal "inactive", db.get_first_value("SELECT status FROM entities WHERE kind='condition'")
        assert_equal %w[days hours minutes months weeks years], db.execute("SELECT period_unit FROM life_metrics ORDER BY period_unit").flatten
        assert_equal (10..15).to_a, db.execute("SELECT length_cm_min FROM life_metrics ORDER BY length_cm_min").flatten
        assert_equal "Alternativa #{artifact.fetch('locale')}", db.get_first_value("SELECT alt FROM media WHERE asset_key='photo'")
        assert_equal "Sobre #{artifact.fetch('locale')}", db.get_first_value("SELECT title FROM sections")
      end
    end
  end

  test "failure in one locale preserves the prior complete release and closes no partial set" do
    assert_equal "succeeded", wait_for_run(JSON.parse(capture.body).fetch("id")).fetch("status")
    first = build_all
    hashes = first.fetch("artifacts").to_h { |a| [ artifact_path(first, a), a.fetch("sha256") ] }
    path = @fixture.records.fetch("section").first.fetch("documents").fetch("fr-FR")
    @fixture.write(path, "<script>alert(1)</script>\n", "document")
    @fixture.seal!
    assert_equal "succeeded", wait_for_run(JSON.parse(capture.body).fetch("id")).fetch("status")
    response = request("POST", "/admin/builds", body: { sourceRevisionId: @fixture.digest, locales: SourceFixture::LOCALES },
      headers: { "Idempotency-Key" => SecureRandom.uuid })
    result = wait_for_run(JSON.parse(response.body).fetch("id"))
    assert_equal "failed", result.fetch("status"), result.inspect
    assert_equal "invalid_document", result.dig("error", "code")
    assert_equal 1, scalar("SELECT COUNT(*) FROM knowledge_releases")
    hashes.each { |file, digest| assert_equal digest, Digest::SHA256.file(file).hexdigest }
    assert_empty Dir.glob(File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test/.build-*"))
  end

  private
    def build_all
      response = request("POST", "/admin/builds", body: { sourceRevisionId: @fixture.digest, locales: SourceFixture::LOCALES },
        headers: { "Idempotency-Key" => SecureRandom.uuid })
      assert_equal "202", response.code, response.body
      result = wait_for_run(JSON.parse(response.body).fetch("id"))
      assert_equal "succeeded", result.fetch("status"), result.inspect
      result.fetch("release")
    end

    def artifact_path(release, artifact)
      File.join(@environment.fetch("HUB_STATE_ROOT"), "releases/test", release.fetch("id"), artifact.fetch("path"))
    end
end
