module CatalogContractFixture
  ROOT = Rails.root.join("../../docs/plans/knowledge-server").cleanpath
  DDL = ROOT.join("contracts/catalog.sql").read.freeze
  MATRIX = JSON.parse(ROOT.join("contracts/catalog-fields.json").read).freeze

  def insert_contract(table, attributes)
    columns = attributes.keys
    @catalog.execute("INSERT INTO #{table} (#{columns.join(',')}) VALUES (#{([ '?' ] * columns.length).join(',')})",
      columns.map { |key| attributes.fetch(key) })
  end

  def entity(id, profile, name: "Nome duplicado Ω")
    insert_contract("entities", id: id, profile: profile, schema_version: 1,
      source_root: "knowledge-test", name: name, normalized_name: "nome duplicado ω")
    insert_contract("sources", entity_id: id, id: "source", title: "Fonte sintética", license_name: "CC BY 4.0")
  end

  def seed_contract
    @catalog.execute("BEGIN")
    insert_contract("catalog_metadata", singleton: 1, schema_version: 2, locale: "pt-BR", content_digest: "a" * 64)
    insert_contract("content_licenses", source_root: "knowledge-test", spdx: "CC-BY-SA-4.0",
      url: "https://creativecommons.org/licenses/by-sa/4.0/", notice: "Créditos do conjunto sintético")
    [ [ "0", 0 ], [ "1", 0 ], [ "2", 0 ], [ "1", 1 ], [ "125", -1 ], [ "-2355", -2 ] ].each do |coefficient, exponent|
      insert_contract("numbers", value: "#{coefficient}e#{exponent}", coefficient: coefficient, exponent: exponent)
    end
    {
      "vocab-a" => "knowledge.vocabulary", "vocab-b" => "knowledge.vocabulary",
      "place-a" => "geo.place", "place-b" => "geo.place",
      "taxon-a" => "life.taxon", "taxon-b" => "life.taxon",
      "breeds" => "life.breed-classification", "living-a" => "life.entry",
      "substance-a" => "substance.definition", "condition-a" => "condition.monograph",
      "organization-a" => "catalog.organization", "product-a" => "catalog.product",
      "product-b" => "catalog.product", "protocol-a" => "clinical.protocol",
      "mesh-a" => "knowledge.mesh-concept", "mesh-b" => "knowledge.mesh-concept",
      "chebi-a" => "substance.chebi-class", "chebi-b" => "substance.chebi-class",
      "regulatory-a" => "catalog.regulatory-concept"
    }.each { |id, profile| entity(id, profile) }
    %w[vocab-a vocab-b].each do |id|
      insert_contract("vocabularies", entity_id: id, purpose: "Filtro", structure: "tree", selection_min: "0e0", selection_max: "1e0")
      insert_contract("concepts", vocabulary_id: id, id: "concept", position: 0, role: "concept", name: "Conceito")
    end
    insert_contract("places", entity_id: "place-a", kind: "region", latitude: "-2355e-2", longitude: "125e-1")
    insert_contract("places", entity_id: "place-b", kind: "region", parent_id: "place-a")
    insert_contract("life_taxa", entity_id: "taxon-a", scientific_name: "Canis lupus", rank: "species", taxonomic_status: "accepted")
    insert_contract("life_taxa", entity_id: "taxon-b", scientific_name: "Canis lupus familiaris", rank: "subspecies", taxonomic_status: "accepted", parent_id: "taxon-a")
    insert_contract("breed_classifications", entity_id: "breeds", taxon_id: "taxon-b")
    insert_contract("life_entries", entity_id: "living-a", classification_id: "breeds", classification_profile: "life.breed-classification")
    insert_contract("substances", entity_id: "substance-a", nature: "chemical", composition_kind: "single")
    insert_contract("conditions", entity_id: "condition-a")
    insert_contract("organizations", entity_id: "organization-a", website: "https://example.invalid")
    %w[product-a product-b].each do |id|
      insert_contract("products", entity_id: id, kind: "medicinal", content_unit: "mL")
      insert_contract("product_formulations", entity_id: id)
      insert_contract("product_components", entity_id: id, id: "component", position: 0,
        substance_id: "substance-a", role: "active", source_id: "source", numerator: "125e-1",
        numerator_unit: "mg", denominator: "1e0", denominator_unit: "mL")
      insert_contract("product_presentations", entity_id: id, id: "presentation", position: 0,
        name: "Frasco Ω", package_count: "1e0", content_value: "1e1", content_unit: "mL", source_id: "source")
    end
    insert_contract("protocols", entity_id: "protocol-a", kind: "vaccine", definition_source_id: "source")
    insert_contract("protocol_product_options", entity_id: "protocol-a", position: 0,
      product_id: "product-a", presentation_id: "presentation", source_id: "source")
    insert_contract("protocol_steps", entity_id: "protocol-a", id: "next", position: 1, name: "Próxima", kind: "booster")
    insert_contract("protocol_steps", entity_id: "protocol-a", id: "first", position: 0, name: "Inicial",
      interval_value: "2e0", interval_unit: "week", interval_basis: "calendar")
    insert_contract("protocol_endings", entity_id: "protocol-a", kind: "repeat", from_step_id: "next", mode: "finite", additional_cycles: "2e0")
    %w[mesh-a mesh-b].each_with_index do |id, index|
      insert_contract("mesh_concepts", entity_id: id, code: "D00000#{index}", version: "2026", source_id: "source")
    end
    insert_contract("mesh_broaders", entity_id: "mesh-b", position: 0, broader_id: "mesh-a")
    insert_contract("mesh_tree_numbers", entity_id: "mesh-b", position: 0, tree_number: "C01.100")
    insert_contract("mesh_tree_numbers", entity_id: "mesh-b", position: 1, tree_number: "D01.200")
    insert_contract("condition_mesh", entity_id: "condition-a", position: 0, concept_id: "mesh-b", relation: "classifiedAs", source_id: "source")
    insert_contract("substance_classifications", entity_id: "substance-a", position: 0,
      concept_id: "mesh-b", concept_profile: "knowledge.mesh-concept", relation: "classifiedAs", source_id: "source")
    %w[chebi-a chebi-b].each_with_index do |id, index|
      insert_contract("chebi_classes", entity_id: id, code: "CHEBI:#{index + 1}", version: "251", kind: index.zero? ? "chemicalClass" : "role", source_id: "source")
    end
    insert_contract("chebi_relations", entity_id: "chebi-a", position: 0, relation: "hasRole", target_id: "chebi-b")
    insert_contract("regulatory_concepts", entity_id: "regulatory-a", system: "https://example.invalid/regulation",
      code: "TEST", code_origin: "local", version: "2026", kind: "useRestriction", authority_id: "organization-a", source_id: "source", assignment_mode: "direct")
    insert_contract("regulatory_jurisdictions", entity_id: "regulatory-a", position: 0, place_id: "place-a")
    insert_contract("product_regulatory", entity_id: "product-a", position: 0, concept_id: "regulatory-a",
      jurisdiction_id: "place-a", authority_id: "organization-a", as_of: "2026-12-04", source_id: "source", scope: "product", notes: "Nota localizada")
    insert_contract("documents", entity_id: "taxon-a", id: "main", locale: "pt-BR", status: "reviewed", markdown: "Página taxonômica Ω", html: "<p>Página taxonômica Ω</p>")
    insert_contract("resources", entity_id: "taxon-a", id: "image", position: 0,
      kind: "image", use: "illustration", alt: "Descrição Ω", license_name: "CC BY 4.0")
    insert_contract("media_objects", sha256: "b" * 64, bytes: 4)
    insert_contract("resource_variants", entity_id: "taxon-a", resource_id: "image", position: 0,
      locale: "pt-BR", mime_type: "image/png", sha256: "b" * 64)
    @catalog.execute("COMMIT")
  end
end
