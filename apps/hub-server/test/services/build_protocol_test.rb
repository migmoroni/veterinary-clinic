require "test_helper"

class BuildProtocolTest < ActiveSupport::TestCase
  test "all contracts including process and release validate against 2020-12" do
    Knowledge::Contracts::DOCUMENTS.each do |name, document|
      assert_empty JSONSchemer.validate_schema(document).to_a, name
    end
  end

  test "the build request selects a known revision and an explicit set of locales" do
    payload = { "sourceRevisionId" => "a" * 64, "locales" => %w[pt-BR en-US] }
    validator = Knowledge::Contracts.schema("build-request")
    assert validator.valid?(payload)
    assert_not validator.valid?(payload.merge("root" => "/tmp"))
    assert_not validator.valid?(payload.merge("locales" => []))
    assert_not validator.valid?(payload.merge("locales" => %w[pt-BR pt-BR]))
    assert_not validator.valid?(payload.merge("locales" => [ "xx-XX" ]))
    assert_not validator.valid?(payload.merge("sourceRevisionId" => "a" * 64 + "\n"))
  end

  test "the process result cannot contain arbitrary errors versions or paths" do
    validator = Knowledge::Contracts.schema("pipeline-result")
    assert validator.valid?({ "protocolVersion" => 1, "ok" => false, "error" => "build_sql_error" })
    assert_not validator.valid?({ "protocolVersion" => 1, "ok" => false, "error" => "secret exception" })
    assert_not validator.valid?({ "protocolVersion" => 1, "ok" => false, "error" => "build_failed", "path" => "/tmp" })
    report = {
      "protocolVersion" => 1, "schemaVersion" => 1, "formatVersion" => 1,
      "releaseId" => SecureRandom.uuid, "sourceRevisionId" => "a" * 64, "codeRevision" => "b" * 40,
      "locales" => [ "pt-BR" ], "versions" => { "python" => "3.14.10", "duckdb" => "2.0.1", "sqlite" => "3.50.4",
        "ruby" => "4.0.10", "commonmarker" => "2.10.1", "marcel" => "1.2.1" },
      "mediaManifest" => { "path" => "media.json", "sha256" => "e" * 64, "bytes" => 32, "objectCount" => 0, "totalBytes" => 0 },
      "artifacts" => [ { "locale" => "pt-BR", "path" => "pt-BR.sqlite3",
        "contentDigest" => "c" * 64, "sha256" => "d" * 64, "bytes" => 4096 } ]
    }
    assert Knowledge::Contracts.schema("build-report").valid?(report)
    assert validator.valid?({ "protocolVersion" => 1, "ok" => true, "report" => report })
    report.fetch("versions")["duckdb"] = "0.0.0"
    assert_not Knowledge::Contracts.schema("build-report").valid?(report)
    report.fetch("versions")["duckdb"] = "2.0.1"
    report.fetch("artifacts").first["path"] = "../pt-BR.sqlite3"
    assert_not Knowledge::Contracts.schema("build-report").valid?(report)
  end
end
