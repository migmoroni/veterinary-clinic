require "test_helper"
require_relative "../support/source_fixture"

class EditorialContractTest < ActiveSupport::TestCase
  test "all editorial schemas are valid 2020-12 contracts" do
    Knowledge::Contracts::DOCUMENTS.each do |name, document|
      assert_empty JSONSchemer.validate_schema(document).to_a, name
    end
  end

  test "media identity and localized alternatives are mandatory and independent of hashes" do
    locales = SourceFixture::LOCALES.to_h { |locale| [ locale, "Imagem #{locale}" ] }
    record = { "id" => SecureRandom.uuid, "entityId" => SecureRandom.uuid, "assetKey" => "product:photo",
      "path" => "assets/photo.png", "contentType" => "image/png", "position" => 0,
      "primary" => true, "captions" => locales, "alts" => locales }
    validator = Knowledge::Contracts.record_schema("media")
    assert validator.valid?(record)
    %w[assetKey alts].each { |key| assert_not validator.valid?(record.except(key)) }
    assert_not validator.valid?(record.merge("alts" => locales.merge("pt-BR" => "")))
    assert_not validator.valid?(record.merge("sha256" => "a" * 64))
  end

  test "object inventory and report descriptor are closed and do not contain source paths" do
    object = { "sha256" => "a" * 64, "bytes" => 128, "contentType" => "image/png", "path" => "objects/#{'a' * 64}" }
    manifest = { "formatVersion" => 1, "objects" => [ object ] }
    validator = Knowledge::Contracts.schema("media-manifest")
    assert validator.valid?(manifest)
    assert_not validator.valid?(manifest.merge("objects" => [ object.merge("sourcePath" => "/tmp/source") ]))
    assert_not validator.valid?(manifest.merge("objects" => [ object.merge("path" => "../outside") ]))
    assert_not validator.valid?(manifest.merge("objects" => [ object, object ]))
    assert validator.valid?(manifest.merge("objects" => []))
    descriptor = { "path" => "media.json", "sha256" => "b" * 64, "bytes" => 100, "objectCount" => 1, "totalBytes" => 128 }
    assert validator.ref("#/$defs/descriptor").valid?(descriptor)
    assert_not validator.ref("#/$defs/descriptor").valid?(descriptor.merge("path" => "/tmp/media.json"))
  end

  test "native DDL enforces editorial references alternatives and object paths" do
    SQLite3::Database.new(":memory:") do |database|
      database.execute_batch(File.read(Rails.root.join("contracts/catalog.sql")))
      database.execute("INSERT INTO entities VALUES ('owner', 'product', 'active', 'Name', 'name', NULL)")
      database.execute("INSERT INTO sections VALUES ('section', 'owner', 'about', 'About', 0)")
      database.execute("INSERT INTO documents VALUES ('section', 'Text', '<p>Text</p>')")
      database.execute("INSERT INTO assets VALUES ('photo', ?, 128, 'image/png', ?)", [ "a" * 64, "objects/#{'a' * 64}" ])
      database.execute("INSERT INTO media VALUES ('placement', 'owner', 'photo', '', 'Alternative', 0, 1)")
      database.execute("INSERT INTO document_entities VALUES ('section', 'owner')")
      database.execute("INSERT INTO document_assets VALUES ('section', 'photo')")
      assert_empty database.execute("PRAGMA foreign_key_check")
      assert_raises(SQLite3::ConstraintException) { database.execute("INSERT INTO document_assets VALUES ('section', 'missing')") }
      assert_raises(SQLite3::ConstraintException) { database.execute("UPDATE media SET alt='' ") }
      assert_raises(SQLite3::ConstraintException) { database.execute("UPDATE assets SET object_path='../outside'") }
      assert_raises(SQLite3::ConstraintException) { database.execute("INSERT INTO document_entities VALUES ('section', 'missing')") }
    end
  end

  test "document byte limits and extension are checked in the source inventory" do
    entry = { "path" => "documents/about.md", "kind" => "document", "bytes" => 1048576, "sha256" => "a" * 64 }
    source = { "formatVersion" => 1, "locales" => SourceFixture::LOCALES, "files" => [ entry ] }
    validator = Knowledge::Contracts.schema("source")
    assert validator.valid?(source)
    entry["bytes"] += 1
    assert_not validator.valid?(source)
    entry["bytes"] = 100
    entry["path"] = "documents/about.html"
    assert_not validator.valid?(source)
  end
end
