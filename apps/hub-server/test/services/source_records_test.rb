require "test_helper"
require_relative "../support/source_fixture"

class SourceRecordsTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir("hub-records-")
    @fixture = SourceFixture.new(@root)
  end

  teardown { FileUtils.remove_entry(@root) }

  test "records are traversed per file without retaining translated payloads" do
    records = Knowledge::SourceRecords.new(root: @root, manifest: @fixture.manifest)
    first = records["translation"].first
    @fixture.records.fetch("translation").first["summary"] = "Updated on disk"
    @fixture.write!
    second = records["translation"].first
    assert_nil first.fetch("summary")
    assert_equal "Updated on disk", second.fetch("summary")
    assert_nil records.location(second)
  end

  test "file row count and encoded record bytes have explicit bounds and relative locations" do
    path = @fixture.root.join("records/translation.json")
    File.write(path, JSON.generate(Array.new(Knowledge::SourceRecords::MAX_FILE_ROWS + 1, {})))
    records = Knowledge::SourceRecords.new(root: @root, manifest: @fixture.manifest)
    error = assert_raises(Knowledge::Failure) { records["translation"].to_a }
    assert_equal({ "file" => "records/translation.json" }, error.location)
    File.write(path, JSON.generate([ { "text" => "a" * Knowledge::SourceRecords::MAX_RECORD_BYTES } ]))
    error = assert_raises(Knowledge::Failure) { records["translation"].to_a }
    assert_equal({ "file" => "records/translation.json", "record" => 0 }, error.location)
  end

  test "tree depth includes previously checked ancestors regardless of source order" do
    parent = "br"
    32.times do |index|
      id = "place-#{index}"
      @fixture.records["place"] << @fixture.records.fetch("place").first.merge("id" => id, "parentId" => parent)
      SourceFixture::LOCALES.each do |locale|
        @fixture.records["translation"] << { "entityId" => id, "locale" => locale, "name" => id, "aliases" => [], "summary" => nil }
      end
      parent = id
    end
    2.times do
      @fixture.write!
      error = assert_raises(Knowledge::Failure) { Knowledge::SourceContract.new(root: @root, manifest: @fixture.manifest).validate! }
      assert_equal "invalid_source", error.code
      @fixture.records.fetch("place").reverse!
    end
    @fixture.records.fetch("place").reject! { |row| row.fetch("id") == "place-31" }
    @fixture.records.fetch("translation").reject! { |row| row.fetch("entityId") == "place-31" }
    @fixture.write!
    assert Knowledge::SourceContract.new(root: @root, manifest: @fixture.manifest).validate!
  end

  test "canonical audit verifies byte integrity and derives six-locale coverage" do
    report = Knowledge::SourceAudit.new(root: @root).call
    assert_equal @fixture.digest, report.fetch("sourceDigest")
    assert_equal 7, report.fetch("translationsByLocale").fetch("pt-BR")
    File.write(@fixture.root.join("records/product.json"), "[]")
    error = assert_raises(Knowledge::Failure) { Knowledge::SourceAudit.new(root: @root).call }
    assert_equal "invalid_source", error.code
    assert_equal({ "file" => "records/product.json" }, error.location)
  end
end
