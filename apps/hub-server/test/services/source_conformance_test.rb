require "test_helper"
require_relative "../support/validator_fixtures"

class SourceConformanceTest < ActiveSupport::TestCase
  include ValidatorFixtures

  setup do
    @base = Pathname.new(Dir.mktmpdir("hub-source-conformance-"))
    @output = @base.join("output")
    @output.mkdir(0o700)
    @contract = Knowledge::ValidatorContract.new
    @process = isolated_validator_process
  end

  teardown { FileUtils.remove_entry(@base) }

  test "the delivered positive and negative cases preserve their exact reports without network or data checkout" do
    input = @base.join("conformance")
    extract_validator_fixture("conformance", input)
    cases = JSON.parse(input.join("cases.json").read)
    assert_equal @contract.profiles.map { |profile| profile.fetch("profile") }.sort, cases.fetch("profiles")
    assert_equal 15, cases.fetch("cases").length
    cases.fetch("cases").each do |item|
      root = input.join(item.fetch("root"))
      result = if item.fetch("mode") == "publication"
        @process.publication(root: root, ids: item.fetch("ids"), locale: item.fetch("locale"), working_directory: @output)
      else
        @process.authoring(root: root, working_directory: @output)
      end
      assert_equal({ "protocolVersion" => 1, "status" => item.fetch("exitCode").zero? ? "valid" : "invalid",
        "identity" => @contract.identity, "report" => item.fetch("report") }, result, item.fetch("name"))
      assert_equal result, JSON.parse(@output.join("validator-result.json").read)
    end
  end

  test "all production examples validate and all their fields have concrete destinations" do
    input = @base.join("production-examples")
    extract_validator_fixture("archive", input)
    matrix = JSON.parse(Rails.root.join("../../docs/plans/knowledge-server/contracts/catalog-fields.json").read)
    seen = Set.new
    compositions = ValidatorFixtures::LOCK.fetch("compositions")
    assert_equal 12, compositions.length
    compositions.each do |composition|
      root = input.join(composition)
      result = @process.authoring(root: root.join("knowledge"), working_directory: @output)
      assert_equal "valid", result.fetch("status"), "#{composition}: #{result.fetch('report')}"
      %w[knowledge knowledge-taxonomies].each do |name|
        Dir[root.join(name, "**/_entity.json")].sort.each do |path|
          record = JSON.parse(File.read(path))
          profile = record.fetch("profile")
          seen << profile
          fields = matrix.fetch("common") + matrix.fetch("profiles").fetch(profile).fetch("fields")
          patterns = fields.map { |field| field.fetch("field").split("/") }
          scalar_paths(record).each do |field|
            segments = field.split("/")
            assert patterns.any? { |pattern| match_field?(pattern, segments) }, "#{profile}: #{field} is not projected"
          end
        end
      end
    end
    assert_equal @contract.profiles.map { |profile| profile.fetch("profile") }.sort, seen.to_a.sort
  end

  test "proposed HTTP contracts are closed and separate editorial selection from build identity" do
    capture = proposed_schema("capture-request")
    assert capture.valid?({ "editorial" => "knowledge-test" })
    assert capture.valid?({ "editorial" => "knowledge" })
    [ {}, { "editorial" => "../knowledge" }, { "editorial" => "knowledge", "sourceDigest" => "a" * 64 } ].each do |value|
      assert_not capture.valid?(value)
    end
    build = proposed_schema("build-request")
    request = { "sourceRevisionId" => "a" * 64, "locales" => [ "pt-BR", "en-US" ],
      "selection" => { "ids" => [ "entry-a" ], "dependencyPolicy" => "require-explicit" } }
    assert build.valid?(request)
    assert_not build.valid?(request.except("selection"))
    assert_not build.valid?(request.deep_merge("selection" => { "ids" => [ "entry-a", "entry-a" ] }))
    assert_not build.valid?(request.deep_merge("selection" => { "ids" => [ "entry-a\n" ] }))
    assert_not build.valid?(request.deep_merge("selection" => { "dependencyPolicy" => "implicit" }))
    assert_not build.valid?(request.merge("root" => "/tmp/knowledge"))
    assert proposed_schema("validator-supervision").valid?(Knowledge::ValidatorContract::LIMITS)
  end

  test "the real package receives a full maximum selection and explicitly reports diagnostic truncation" do
    input = @base.join("conformance")
    extract_validator_fixture("conformance", input)
    ids = Array.new(100000) { |index| "entry-#{index.to_s.rjust(6, '0')}-" + "x" * 187 }
    result = @process.publication(root: input.join("sources/editorial/knowledge"), ids: ids,
      locale: "pt-BR", working_directory: @output)
    assert_equal "invalid", result.fetch("status")
    report = result.fetch("report")
    assert_equal 100000, report.fetch("selected")
    assert report.fetch("truncated")
    assert_equal 1001, report.fetch("diagnostics").length
    assert_equal 1, report.fetch("diagnostics").count { |diagnostic| diagnostic.fetch("code") == "limit.diagnostics" }
  end

  test "revision snapshots keep the selected editorial, shared section registry and license notice" do
    files = [ "LICENSE.md", "knowledge-taxonomies/_standards/sections.json", "knowledge-test/domain/editorial/a/_entity.json" ].map do |path|
      { "path" => path, "bytes" => 1, "sha256" => "b" * 64 }
    end
    revision = { "schemaVersion" => 2, "id" => "a" * 64, "editorial" => "knowledge-test",
      "validatorIdentity" => @contract.identity, "files" => files, "fileCount" => 3, "totalBytes" => 3 }
    schema = proposed_schema("revision")
    assert schema.valid?(revision)
    %w[knowledge/other/_entity.json knowledge-test/../outside knowledge-test/backups/a knowledge-test/nao-usar/a].each do |path|
      assert_not schema.valid?(revision.merge("files" => files + [ { "path" => path, "bytes" => 1, "sha256" => "c" * 64 } ]))
    end
    assert_not schema.valid?(revision.merge("files" => files.drop(1)))
    assert_not schema.valid?(revision.merge("files" => files.reject { |file| file.fetch("path").include?("sections.json") }))
  end

  private
    def proposed_schema(name)
      document = JSON.parse(Rails.root.join("../../docs/plans/knowledge-server/contracts/#{name}.schema.json").read)
      JSONSchemer.schema(document, regexp_resolver: "ecma", ref_resolver: @contract.method(:resolve_reference))
    end

    def match_field?(pattern, field)
      pattern.length == field.length && pattern.zip(field).all? { |expected, actual| expected == "*" || expected == actual }
    end

    def scalar_paths(value, path = "")
      case value
      when Hash
        value.flat_map { |key, item| scalar_paths(item, "#{path}/#{key}") }
      when Array
        value.flat_map { |item| scalar_paths(item, "#{path}/*") }
      else
        [ path.start_with?("/data/concepts/") ? path.gsub("/children/*", "") : path ]
      end
    end
end
