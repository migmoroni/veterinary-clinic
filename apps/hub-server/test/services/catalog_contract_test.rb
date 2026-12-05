require "test_helper"
require_relative "../support/catalog_contract_fixture"

class CatalogContractTest < ActiveSupport::TestCase
  include CatalogContractFixture

  setup do
    @catalog = SQLite3::Database.new(":memory:")
    @catalog.execute_batch(DDL)
    seed_contract
  end

  teardown { @catalog.close }

  test "the proposed native DDL has all profiles, strict tables and nonnull primary keys" do
    assert_equal 2, @catalog.get_first_value("PRAGMA user_version")
    assert_equal 1_447_384_139, @catalog.get_first_value("PRAGMA application_id")
    assert_equal 13, @catalog.get_first_value("SELECT count(DISTINCT profile) FROM entities")
    assert_equal MATRIX.fetch("profiles").keys.sort, @catalog.execute("SELECT profile FROM profiles ORDER BY profile").flatten
    @catalog.execute("PRAGMA table_list").reject { |row| row[1].start_with?("sqlite_") }.each do |row|
      name = row[1]
      assert_equal 1, row[4], "#{name}: WITHOUT ROWID"
      assert_equal 1, row[5], "#{name}: STRICT"
      @catalog.execute("PRAGMA table_xinfo(#{name})").select { |column| column[5].positive? }.each do |column|
        assert_equal 1, column[3], "#{name}.#{column[1]}: primary key must be NOT NULL"
      end
      assert_empty @catalog.execute("PRAGMA table_xinfo(#{name})").select { |column| %w[REAL DOUBLE FLOAT].include?(column[2]) }
    end
    assert_empty @catalog.execute("PRAGMA foreign_key_check")
    assert_equal "ok", @catalog.get_first_value("PRAGMA integrity_check")
  end

  test "every field destination and every app query resolves against the proposed DDL" do
    fields = MATRIX.fetch("common") + MATRIX.fetch("profiles").values.flat_map { |profile| profile.fetch("fields") }
    assert_equal 286, fields.length
    fields.each do |field|
      assert field.fetch("columns").any?
      field.fetch("columns").reject { |destination| destination.start_with?("@") }.each do |destination|
        table, column = destination.split(".")
        assert_includes @catalog.execute("PRAGMA table_xinfo(#{table})").map { |row| row[1] }, column, destination
      end
    end
    MATRIX.fetch("queries").each_value do |sql|
      @catalog.prepare(sql) do |statement|
        statement.bind_parameter_count.times { |index| statement.bind_param(index + 1, "fixture") }
        statement.execute.close
      end
    end
  end

  test "profile and global reference integrity refuse wrong specializations and broken links" do
    assert_raises(SQLite3::ConstraintException) { insert_contract("life_taxa", entity_id: "product-a") }
    entity("living-wrong", "life.entry")
    assert_raises(SQLite3::ConstraintException) do
      insert_contract("life_entries", entity_id: "living-wrong", classification_id: "condition-a", classification_profile: "life.taxon")
    end
    assert_raises(SQLite3::ConstraintException) do
      insert_contract("product_taxa", entity_id: "product-a", position: 0, taxon_id: "condition-a", source_id: "source")
    end
    assert_raises(SQLite3::ConstraintException) { entity("unknown", "unregistered.profile") }
    assert_raises(SQLite3::ConstraintException) { entity(nil, "life.entry") }
  end

  test "local IDs belong to their owner and names can repeat" do
    assert_equal 2, @catalog.get_first_value("SELECT count(*) FROM product_presentations WHERE id='presentation'")
    assert_equal 2, @catalog.get_first_value("SELECT count(*) FROM concepts WHERE id='concept'")
    insert_contract("product_presentations", entity_id: "product-b", id: "only-b", position: 1,
      name: "Outro", package_count: "1e0", content_value: "1e0", content_unit: "mL", source_id: "source")
    assert_raises(SQLite3::ConstraintException) do
      insert_contract("protocol_product_options", entity_id: "protocol-a", position: 1,
        product_id: "product-a", presentation_id: "only-b", source_id: "source")
    end
    insert_contract("sources", entity_id: "product-b", id: "only-b", title: "Privada ao proprietário")
    assert_raises(SQLite3::ConstraintException) do
      insert_contract("product_market_areas", entity_id: "product-a", position: 0, place_id: "place-a", source_id: "only-b")
    end
    assert_equal 2, @catalog.get_first_value("SELECT count(*) FROM entities WHERE profile='catalog.product' AND name='Nome duplicado Ω'")
  end

  test "life classification preserves the descriptive breed level and scientific ancestors" do
    assert_equal [ [ "breeds", "life.breed-classification" ] ], @catalog.execute("SELECT classification_id,classification_profile FROM life_entries WHERE entity_id='living-a'")
    assert_equal [ [ "taxon-b", "taxon-a", "subspecies", 0 ], [ "taxon-a", nil, "species", 1 ] ],
      @catalog.execute(MATRIX.fetch("queries").fetch("life.taxon"), id: "taxon-b")
    entity("species-object", "life.entry")
    insert_contract("life_entries", entity_id: "species-object", classification_id: "taxon-a", classification_profile: "life.taxon")
    assert_equal "taxon-a", @catalog.get_first_value("SELECT classification_id FROM life_entries WHERE entity_id='species-object'")
  end

  test "MeSH joins two domains once and ChEBI distinguishes roles" do
    assert_equal [ [ "condition-a", "substance-a", "mesh-b" ] ], @catalog.execute(
      "SELECT c.entity_id,s.entity_id,m.entity_id FROM condition_mesh c JOIN substance_classifications s ON s.concept_id=c.concept_id JOIN mesh_concepts m ON m.entity_id=c.concept_id")
    assert_equal [ [ "C01.100" ], [ "D01.200" ] ], @catalog.execute("SELECT tree_number FROM mesh_tree_numbers WHERE entity_id='mesh-b' ORDER BY position")
    assert_equal "hasRole", @catalog.get_first_value("SELECT relation FROM chebi_relations")
  end

  test "numeric text roundtrips exact boundaries without REAL coercion" do
    [ [ "1" * 1000, -10000 ], [ "-" + "9" * 1000, 10000 ], [ "12345678901234567890123456789", -29 ] ].each do |coefficient, exponent|
      canonical = "#{coefficient}e#{exponent}"
      insert_contract("numbers", value: canonical, coefficient: coefficient, exponent: exponent)
      assert_equal [ [ canonical, coefficient, exponent, "text" ] ], @catalog.execute(
        "SELECT value,coefficient,exponent,typeof(value) FROM numbers WHERE value=?", [ canonical ])
    end
    [ [ "01e0", "01", 0 ], [ "10e0", "10", 0 ], [ "-0e0", "-0", 0 ],
      [ "0e1", "0", 1 ], [ "1e10001", "1", 10001 ], [ "--1e0", "--1", 0 ],
      [ 0.1, "1", -1 ], [ "Infinity", "Infinity", 0 ], [ "1" * 1001 + "e0", "1" * 1001, 0 ] ].each do |value, coefficient, exponent|
      assert_raises(SQLite3::ConstraintException) { insert_contract("numbers", value: value, coefficient: coefficient, exponent: exponent) }
    end
    assert_nil @catalog.get_first_value("SELECT definition_source_id FROM substances WHERE entity_id='substance-a'")
  end

  test "protocol sequence keeps periods until the next item and endings use local IDs" do
    rows = @catalog.execute(MATRIX.fetch("queries").fetch("clinical.protocol"), id: "protocol-a")
    assert_equal %w[first next], rows.map { |row| row[1] }
    assert_equal [ "2e0", "week", "calendar" ], rows.first.last(3)
    assert_nil rows.last[4]
    assert_equal [ [ "repeat", "next", "finite", "2e0" ] ], @catalog.execute("SELECT kind,from_step_id,mode,additional_cycles FROM protocol_endings")
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE protocol_endings SET from_step_id='missing'") }
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE protocol_steps SET interval_basis='elapsed' WHERE id='first'") }
  end

  test "taxonomic pages, Unicode, rights and localized descriptors share the catalog" do
    assert_equal "Página taxonômica Ω", @catalog.get_first_value("SELECT markdown FROM documents WHERE entity_id='taxon-a'")
    assert_equal [ [ "image", "image", "illustration", "Descrição Ω", "pt-BR", "image/png", "b" * 64, 4 ] ],
      @catalog.execute(MATRIX.fetch("queries").fetch("resources"), id: "taxon-a")
    assert_equal "CC-BY-SA-4.0", @catalog.get_first_value("SELECT spdx FROM content_licenses")
    assert_equal "CC BY 4.0", @catalog.get_first_value("SELECT license_name FROM resources")
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE catalog_metadata SET schema_version=3") }
    assert_raises(SQLite3::ConstraintException) do
      insert_contract("documents", entity_id: "mesh-a", id: "main", locale: "en-US", status: "reviewed", markdown: "Other locale", html: "<p>Other locale</p>")
    end
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE documents SET locale='en-US'") }
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE resource_variants SET locale='en-US'") }
    assert_raises(SQLite3::ConstraintException) { @catalog.execute("UPDATE catalog_metadata SET locale='en-US'") }
  end

  test "a second catalog carries only its chosen translation" do
    second = SQLite3::Database.new(":memory:")
    second.execute_batch(DDL)
    second.execute("INSERT INTO catalog_metadata VALUES (1,2,'en-US',?)", [ "a" * 64 ])
    assert_equal "en-US", second.get_first_value("SELECT locale FROM catalog_metadata")
    assert_equal "pt-BR", @catalog.get_first_value("SELECT locale FROM catalog_metadata")
    assert_empty second.execute("SELECT * FROM documents")
  ensure
    second&.close
  end
end
