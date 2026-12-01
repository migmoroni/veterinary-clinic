CREATE VIEW source_entities AS
  SELECT id, 'product' AS kind, status FROM src_product
  UNION ALL SELECT id, 'manufacturer', status FROM src_manufacturer
  UNION ALL SELECT id, 'active_ingredient', status FROM src_active_ingredient
  UNION ALL SELECT id, 'condition', status FROM src_condition
  UNION ALL SELECT id, 'life', status FROM src_life
  UNION ALL SELECT id, 'place', status FROM src_place
  UNION ALL SELECT id, 'protocol', status FROM src_protocol;

CREATE VIEW localized_translations AS
  SELECT translation.* FROM src_translation AS translation
  JOIN build_locale ON translation.locale = build_locale.locale;

CREATE VIEW projected_entities AS
  SELECT entity.id, entity.kind, entity.status,
    CASE WHEN entity.kind = 'life' THEN term.labels[build_locale.locale]
      ELSE translation.name END AS name,
    translation.summary
  FROM source_entities AS entity
  JOIN localized_translations AS translation ON entity.id = translation.entityId
  CROSS JOIN build_locale
  LEFT JOIN src_life AS life ON entity.kind = 'life' AND entity.id = life.id
  LEFT JOIN src_term AS term ON life.taxonId = term.id;

CREATE VIEW projected_aliases AS
  SELECT translation.entityId AS entity_id, item.alias, item.ordinality - 1 AS position
  FROM localized_translations AS translation,
    UNNEST(translation.aliases) WITH ORDINALITY AS item(alias, ordinality);

CREATE VIEW projected_taxonomies AS
  SELECT id, domain, purpose, labels[locale] AS label FROM src_taxonomy CROSS JOIN build_locale;
CREATE VIEW projected_terms AS
  SELECT id, taxonomyId AS taxonomy_id, parentId AS parent_id, position, rank,
    maxSelections AS max_selections, labels[locale] AS label
  FROM src_term CROSS JOIN build_locale;
CREATE VIEW projected_places AS
  SELECT id, 'place' AS entity_kind, placeType AS place_type, parentId AS parent_id,
    latitude, longitude FROM src_place;
CREATE VIEW projected_place_country_codes AS
  SELECT id AS place_id, UNNEST(countryCodes) AS code FROM src_place;
CREATE VIEW projected_manufacturers AS
  SELECT id, 'manufacturer' AS entity_kind, typeTermId AS type_term_id, website FROM src_manufacturer;
CREATE VIEW projected_active_ingredients AS
  SELECT id, 'active_ingredient' AS entity_kind, typeTermId AS type_term_id,
    scientificName AS scientific_name, casNumber AS cas_number, atcVetCode AS atc_vet_code
  FROM src_active_ingredient;
CREATE VIEW projected_ingredient_denomination_standards AS
  SELECT id AS ingredient_id, UNNEST(denominationStandards) AS standard FROM src_active_ingredient;
CREATE VIEW projected_conditions AS
  SELECT id, 'condition' AS entity_kind, typeTermId AS type_term_id FROM src_condition;
CREATE VIEW projected_products AS
  SELECT id, 'product' AS entity_kind, typeTermId AS type_term_id, manufacturerId AS manufacturer_id,
    treatmentKind AS treatment_kind, therapeuticSpectrum AS therapeutic_spectrum,
    regulatoryIdentifiers.brazilMapa AS brazil_mapa,
    regulatoryIdentifiers.unitedStatesNada AS united_states_nada,
    regulatoryIdentifiers.unitedStatesAnada AS united_states_anada,
    regulatoryIdentifiers.gtinEan AS gtin_ean FROM src_product;
CREATE VIEW projected_product_ingredients AS
  SELECT product.id AS product_id, item.id AS ingredient_id, item.ordinality - 1 AS position
  FROM src_product AS product,
    UNNEST(product.activeIngredientIds) WITH ORDINALITY AS item(id, ordinality);
CREATE VIEW projected_product_life_stages AS
  SELECT id AS product_id, UNNEST(lifeStages) AS stage FROM src_product;
CREATE VIEW projected_life_profiles AS
  SELECT id, 'life' AS entity_kind, taxonId AS taxon_id, sizeTermId AS size_term_id FROM src_life;
CREATE VIEW projected_life_metrics AS
  SELECT lifeId AS life_id, sex, stage, periodUnit AS period_unit, periodMin AS period_min,
    periodMax AS period_max, liveWeightKgMin AS live_weight_kg_min,
    liveWeightKgMax AS live_weight_kg_max, leanWeightKgMin AS lean_weight_kg_min,
    leanWeightKgMax AS lean_weight_kg_max, heightCmMin AS height_cm_min, heightCmMax AS height_cm_max,
    lengthCmMin AS length_cm_min, lengthCmMax AS length_cm_max
  FROM src_life_metric;
CREATE VIEW projected_entity_places AS
  SELECT id AS entity_id, UNNEST(regionIds) AS place_id, 'region' AS relation FROM src_product
  UNION ALL SELECT id, UNNEST(regionIds), 'region' FROM src_manufacturer
  UNION ALL SELECT id, UNNEST(regionIds), 'region' FROM src_active_ingredient
  UNION ALL SELECT id, UNNEST(regionIds), 'region' FROM src_condition
  UNION ALL SELECT id, UNNEST(originPlaceIds), 'origin' FROM src_life;
CREATE VIEW projected_entity_terms AS
  SELECT entityId AS entity_id, termId AS term_id, relation, position FROM src_association;
CREATE VIEW projected_protocols AS
  SELECT id, 'protocol' AS entity_kind, kind FROM src_protocol;
CREATE VIEW projected_protocol_products AS
  SELECT protocol.id AS protocol_id, item.id AS product_id, item.ordinality - 1 AS position
  FROM src_protocol AS protocol, UNNEST(protocol.productIds) WITH ORDINALITY AS item(id, ordinality);
CREATE VIEW projected_protocol_doses AS
  SELECT protocol.id AS protocol_id, item.dose.id AS id, item.dose.label[locale] AS label,
    item.dose.validityValue AS validity_value, item.dose.validityUnit AS validity_unit,
    item.ordinality - 1 AS position
  FROM src_protocol AS protocol CROSS JOIN build_locale,
    UNNEST(protocol.doses) WITH ORDINALITY AS item(dose, ordinality);

CREATE VIEW projected_sections AS
  SELECT id, entityId AS entity_id, key, titles[locale] AS title, position
  FROM src_section CROSS JOIN build_locale;
CREATE VIEW projected_documents AS
  SELECT section_id, markdown, html FROM src_editorial_documents JOIN build_locale USING (locale);
CREATE VIEW projected_assets AS
  SELECT asset_key, sha256, bytes, content_type, object_path FROM src_editorial_assets;
CREATE VIEW projected_media AS
  SELECT id, entity_id, asset_key, caption, alt, position, is_primary
  FROM src_editorial_media JOIN build_locale USING (locale);
CREATE VIEW projected_document_entities AS
  SELECT section_id, entity_id FROM src_editorial_document_entities JOIN build_locale USING (locale);
CREATE VIEW projected_document_assets AS
  SELECT section_id, asset_key FROM src_editorial_document_assets JOIN build_locale USING (locale);
