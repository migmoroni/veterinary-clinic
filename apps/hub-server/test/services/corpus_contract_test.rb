require "test_helper"
require_relative "../support/source_fixture"

class CorpusContractTest < ActiveSupport::TestCase
  test "life metrics preserve all authoring period units and length measurements" do
    fixture = SourceFixture.new(Dir.mktmpdir("corpus-contract-"))
    metric = fixture.records.fetch("life_metric").first.merge("lengthCmMin" => 20, "lengthCmMax" => 40)
    %w[minutes hours days weeks months years].each do |unit|
      assert Knowledge::Contracts.record_schema("life_metric").valid?(metric.merge("periodUnit" => unit)), unit
    end
    assert_not Knowledge::Contracts.record_schema("life_metric").valid?(metric.merge("lengthCmMax" => Float::INFINITY))
  ensure
    FileUtils.remove_entry(fixture.root) if fixture
  end

  test "metadata records have bounded file row and index budgets" do
    assert_equal 10_000, Knowledge::SourceRecords::MAX_FILE_ROWS
    assert_equal 1_000_000, Knowledge::SourceRecords::MAX_ROWS
    assert_equal 128 * 1024, Knowledge::SourceRecords::MAX_RECORD_BYTES
    assert_equal 64 * 1024**2, Knowledge::SourceContract::MAX_INDEX_BYTES
  end
end
