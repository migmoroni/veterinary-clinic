PRAGMA foreign_keys = ON;
PRAGMA application_id = 1447384139;
PRAGMA user_version = 1;

CREATE TABLE catalog_metadata (
  singleton INTEGER PRIMARY KEY NOT NULL CHECK (singleton = 1),
  schema_version INTEGER NOT NULL CHECK (schema_version = 1),
  locale TEXT NOT NULL CHECK (locale IN ('pt-BR', 'pt-PT', 'gn-PY', 'en-US', 'es-ES', 'fr-FR')),
  content_digest TEXT NOT NULL CHECK (length(content_digest) = 64 AND content_digest NOT GLOB '*[^0-9a-f]*')
) STRICT;

CREATE TABLE entities (
  id TEXT PRIMARY KEY NOT NULL CHECK (length(id) BETWEEN 1 AND 192),
  kind TEXT NOT NULL CHECK (kind IN ('product', 'manufacturer', 'active_ingredient', 'condition', 'life', 'place', 'protocol')),
  status TEXT NOT NULL CHECK (status IN ('active', 'inactive')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 512),
  normalized_name TEXT NOT NULL CHECK (length(trim(normalized_name)) > 0),
  summary TEXT CHECK (summary IS NULL OR length(trim(summary)) BETWEEN 1 AND 4000),
  UNIQUE (id, kind)
) STRICT;
CREATE INDEX entities_search ON entities (kind, normalized_name, id);

CREATE TABLE aliases (
  entity_id TEXT NOT NULL REFERENCES entities(id),
  alias TEXT NOT NULL CHECK (length(trim(alias)) BETWEEN 1 AND 512),
  normalized_alias TEXT NOT NULL CHECK (length(trim(normalized_alias)) > 0),
  position INTEGER NOT NULL CHECK (position >= 0),
  PRIMARY KEY (entity_id, alias),
  UNIQUE (entity_id, position)
) STRICT;
CREATE INDEX aliases_search ON aliases (normalized_alias, entity_id);

CREATE TABLE taxonomies (
  id TEXT PRIMARY KEY NOT NULL CHECK (length(id) BETWEEN 1 AND 192),
  domain TEXT NOT NULL CHECK (domain IN ('product', 'manufacturer', 'active_ingredient', 'condition', 'life')),
  purpose TEXT NOT NULL CHECK (purpose IN ('type', 'classification', 'target', 'size')),
  label TEXT NOT NULL CHECK (length(trim(label)) BETWEEN 1 AND 512),
  UNIQUE (domain, purpose)
) STRICT;

CREATE TABLE terms (
  id TEXT PRIMARY KEY NOT NULL CHECK (length(id) BETWEEN 1 AND 192),
  taxonomy_id TEXT NOT NULL REFERENCES taxonomies(id),
  parent_id TEXT,
  position INTEGER NOT NULL CHECK (position >= 0),
  rank TEXT CHECK (rank IS NULL OR rank IN ('domain', 'kingdom', 'phylum', 'class', 'order', 'family', 'genus', 'species', 'breed', 'variety')),
  max_selections INTEGER CHECK (max_selections IS NULL OR max_selections > 0),
  label TEXT NOT NULL CHECK (length(trim(label)) BETWEEN 1 AND 512),
  UNIQUE (id, taxonomy_id),
  UNIQUE (taxonomy_id, parent_id, position),
  FOREIGN KEY (parent_id, taxonomy_id) REFERENCES terms(id, taxonomy_id) DEFERRABLE INITIALLY DEFERRED,
  CHECK (parent_id IS NULL OR parent_id <> id)
) STRICT;
CREATE UNIQUE INDEX terms_root_position ON terms (taxonomy_id, position) WHERE parent_id IS NULL;
CREATE INDEX terms_parent ON terms (parent_id, position);

CREATE TABLE places (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'place' CHECK (entity_kind = 'place'),
  place_type TEXT NOT NULL CHECK (place_type IN ('country', 'region', 'city', 'territory', 'historical_region', 'variable_origin')),
  parent_id TEXT REFERENCES places(id) DEFERRABLE INITIALLY DEFERRED,
  latitude REAL,
  longitude REAL,
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind),
  CHECK (parent_id IS NULL OR parent_id <> id),
  CHECK ((latitude IS NULL AND longitude IS NULL) OR
    (latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180))
) STRICT;
CREATE INDEX places_parent ON places (parent_id);

CREATE TABLE place_country_codes (
  place_id TEXT NOT NULL REFERENCES places(id),
  code TEXT NOT NULL CHECK (length(code) = 2 AND code NOT GLOB '*[^A-Z]*'),
  PRIMARY KEY (place_id, code)
) STRICT;

CREATE TABLE manufacturers (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'manufacturer' CHECK (entity_kind = 'manufacturer'),
  type_term_id TEXT NOT NULL REFERENCES terms(id),
  website TEXT CHECK (website IS NULL OR length(trim(website)) > 0),
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;

CREATE TABLE active_ingredients (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'active_ingredient' CHECK (entity_kind = 'active_ingredient'),
  type_term_id TEXT NOT NULL REFERENCES terms(id),
  scientific_name TEXT,
  cas_number TEXT,
  atc_vet_code TEXT,
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;

CREATE TABLE ingredient_denomination_standards (
  ingredient_id TEXT NOT NULL REFERENCES active_ingredients(id),
  standard TEXT NOT NULL CHECK (standard IN ('dcb', 'inn', 'usan', 'ban', 'jan')),
  PRIMARY KEY (ingredient_id, standard)
) STRICT;

CREATE TABLE conditions (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'condition' CHECK (entity_kind = 'condition'),
  type_term_id TEXT NOT NULL REFERENCES terms(id),
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;

CREATE TABLE products (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'product' CHECK (entity_kind = 'product'),
  type_term_id TEXT NOT NULL REFERENCES terms(id),
  manufacturer_id TEXT REFERENCES manufacturers(id),
  treatment_kind TEXT CHECK (treatment_kind IS NULL OR treatment_kind IN ('vaccine', 'antiparasitic')),
  therapeutic_spectrum TEXT CHECK (therapeutic_spectrum IS NULL OR therapeutic_spectrum IN ('broad', 'narrow')),
  brazil_mapa TEXT,
  united_states_nada TEXT,
  united_states_anada TEXT,
  gtin_ean TEXT,
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;
CREATE INDEX products_type ON products (type_term_id, id);
CREATE INDEX products_manufacturer ON products (manufacturer_id, id);

CREATE TABLE product_ingredients (
  product_id TEXT NOT NULL REFERENCES products(id),
  ingredient_id TEXT NOT NULL REFERENCES active_ingredients(id),
  position INTEGER NOT NULL CHECK (position >= 0),
  PRIMARY KEY (product_id, ingredient_id),
  UNIQUE (product_id, position)
) STRICT;
CREATE INDEX product_ingredients_ingredient ON product_ingredients (ingredient_id, product_id);

CREATE TABLE product_life_stages (
  product_id TEXT NOT NULL REFERENCES products(id),
  stage TEXT NOT NULL CHECK (stage IN ('newborn', 'young', 'adult')),
  PRIMARY KEY (product_id, stage)
) STRICT;

CREATE TABLE life_profiles (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'life' CHECK (entity_kind = 'life'),
  taxon_id TEXT NOT NULL UNIQUE REFERENCES terms(id),
  size_term_id TEXT REFERENCES terms(id),
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;

CREATE TABLE life_metrics (
  life_id TEXT NOT NULL REFERENCES life_profiles(id),
  sex TEXT NOT NULL CHECK (sex IN ('male', 'female')),
  stage TEXT NOT NULL CHECK (stage IN ('newborn', 'young', 'adult')),
  period_unit TEXT NOT NULL CHECK (period_unit IN ('minutes', 'hours', 'days', 'weeks', 'months', 'years')),
  period_min REAL CHECK (period_min IS NULL OR period_min >= 0),
  period_max REAL CHECK (period_max IS NULL OR period_max >= 0),
  live_weight_kg_min REAL CHECK (live_weight_kg_min IS NULL OR live_weight_kg_min >= 0),
  live_weight_kg_max REAL CHECK (live_weight_kg_max IS NULL OR live_weight_kg_max >= 0),
  lean_weight_kg_min REAL CHECK (lean_weight_kg_min IS NULL OR lean_weight_kg_min >= 0),
  lean_weight_kg_max REAL CHECK (lean_weight_kg_max IS NULL OR lean_weight_kg_max >= 0),
  height_cm_min REAL CHECK (height_cm_min IS NULL OR height_cm_min >= 0),
  height_cm_max REAL CHECK (height_cm_max IS NULL OR height_cm_max >= 0),
  length_cm_min REAL CHECK (length_cm_min IS NULL OR length_cm_min >= 0),
  length_cm_max REAL CHECK (length_cm_max IS NULL OR length_cm_max >= 0),
  PRIMARY KEY (life_id, sex, stage),
  CHECK (period_min IS NULL OR period_max IS NULL OR period_min <= period_max),
  CHECK (live_weight_kg_min IS NULL OR live_weight_kg_max IS NULL OR live_weight_kg_min <= live_weight_kg_max),
  CHECK (lean_weight_kg_min IS NULL OR lean_weight_kg_max IS NULL OR lean_weight_kg_min <= lean_weight_kg_max),
  CHECK (height_cm_min IS NULL OR height_cm_max IS NULL OR height_cm_min <= height_cm_max),
  CHECK (length_cm_min IS NULL OR length_cm_max IS NULL OR length_cm_min <= length_cm_max),
  CHECK (coalesce(period_min, period_max, live_weight_kg_min, live_weight_kg_max,
    lean_weight_kg_min, lean_weight_kg_max, height_cm_min, height_cm_max, length_cm_min, length_cm_max) IS NOT NULL)
) STRICT;

CREATE TABLE entity_places (
  entity_id TEXT NOT NULL REFERENCES entities(id),
  place_id TEXT NOT NULL REFERENCES places(id),
  relation TEXT NOT NULL CHECK (relation IN ('region', 'origin')),
  PRIMARY KEY (entity_id, place_id, relation)
) STRICT;

CREATE TABLE entity_terms (
  entity_id TEXT NOT NULL REFERENCES entities(id),
  term_id TEXT NOT NULL REFERENCES terms(id),
  relation TEXT NOT NULL CHECK (relation IN ('classification', 'applicable_taxon', 'target')),
  position INTEGER NOT NULL CHECK (position >= 0),
  PRIMARY KEY (entity_id, term_id, relation),
  UNIQUE (entity_id, relation, position)
) STRICT;
CREATE INDEX entity_terms_lookup ON entity_terms (term_id, relation, entity_id);

CREATE TABLE protocols (
  id TEXT PRIMARY KEY NOT NULL,
  entity_kind TEXT NOT NULL DEFAULT 'protocol' CHECK (entity_kind = 'protocol'),
  kind TEXT NOT NULL CHECK (kind IN ('vaccine', 'antiparasitic')),
  FOREIGN KEY (id, entity_kind) REFERENCES entities(id, kind)
) STRICT;

CREATE TABLE protocol_products (
  protocol_id TEXT NOT NULL REFERENCES protocols(id),
  product_id TEXT NOT NULL REFERENCES products(id),
  position INTEGER NOT NULL CHECK (position >= 0),
  PRIMARY KEY (protocol_id, product_id),
  UNIQUE (protocol_id, position)
) STRICT;

CREATE TABLE protocol_doses (
  protocol_id TEXT NOT NULL REFERENCES protocols(id),
  id TEXT NOT NULL CHECK (length(id) BETWEEN 1 AND 192),
  label TEXT NOT NULL CHECK (length(trim(label)) BETWEEN 1 AND 512),
  validity_value INTEGER NOT NULL CHECK (validity_value > 0),
  validity_unit TEXT NOT NULL CHECK (validity_unit IN ('days', 'months', 'years')),
  position INTEGER NOT NULL CHECK (position >= 0),
  PRIMARY KEY (protocol_id, id),
  UNIQUE (protocol_id, position),
  CHECK ((validity_unit = 'days' AND validity_value <= 36600) OR
    (validity_unit = 'months' AND validity_value <= 1200) OR
    (validity_unit = 'years' AND validity_value <= 100))
) STRICT;

CREATE TABLE sections (
  id TEXT PRIMARY KEY NOT NULL,
  entity_id TEXT NOT NULL REFERENCES entities(id),
  key TEXT NOT NULL CHECK (length(trim(key)) BETWEEN 1 AND 64),
  title TEXT NOT NULL CHECK (length(trim(title)) BETWEEN 1 AND 512),
  position INTEGER NOT NULL CHECK (position >= 0),
  UNIQUE (entity_id, key),
  UNIQUE (entity_id, position)
) STRICT;

CREATE TABLE documents (
  section_id TEXT PRIMARY KEY NOT NULL REFERENCES sections(id),
  markdown TEXT NOT NULL CHECK (length(trim(markdown)) > 0),
  html TEXT NOT NULL CHECK (length(trim(html)) > 0)
) STRICT;

CREATE TABLE assets (
  asset_key TEXT PRIMARY KEY NOT NULL CHECK (length(asset_key) BETWEEN 1 AND 192),
  sha256 TEXT NOT NULL CHECK (length(sha256) = 64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  bytes INTEGER NOT NULL CHECK (bytes BETWEEN 1 AND 8589934592),
  content_type TEXT NOT NULL CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/avif', 'video/mp4', 'video/webm', 'audio/mpeg', 'audio/ogg', 'application/pdf')),
  object_path TEXT NOT NULL CHECK (object_path = 'objects/' || sha256)
) STRICT;
CREATE INDEX assets_hash ON assets (sha256);

CREATE TABLE media (
  id TEXT PRIMARY KEY NOT NULL,
  entity_id TEXT NOT NULL REFERENCES entities(id),
  asset_key TEXT NOT NULL REFERENCES assets(asset_key),
  caption TEXT NOT NULL CHECK (length(caption) <= 2000),
  alt TEXT NOT NULL CHECK (length(trim(alt)) BETWEEN 1 AND 2000),
  position INTEGER NOT NULL CHECK (position >= 0),
  is_primary INTEGER NOT NULL CHECK (is_primary IN (0, 1)),
  UNIQUE (entity_id, position)
) STRICT;
CREATE UNIQUE INDEX media_primary ON media (entity_id) WHERE is_primary = 1;
CREATE INDEX media_asset ON media (asset_key, entity_id);

CREATE TABLE document_entities (
  section_id TEXT NOT NULL REFERENCES documents(section_id),
  entity_id TEXT NOT NULL REFERENCES entities(id),
  PRIMARY KEY (section_id, entity_id)
) STRICT;
CREATE INDEX document_entities_target ON document_entities (entity_id, section_id);

CREATE TABLE document_assets (
  section_id TEXT NOT NULL REFERENCES documents(section_id),
  asset_key TEXT NOT NULL REFERENCES assets(asset_key),
  PRIMARY KEY (section_id, asset_key)
) STRICT;
CREATE INDEX document_assets_target ON document_assets (asset_key, section_id);
