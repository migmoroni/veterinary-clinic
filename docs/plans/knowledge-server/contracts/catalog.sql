-- Knowledge catalog; schema 2.
PRAGMA foreign_keys = ON;
PRAGMA application_id = 1447384139;
PRAGMA user_version = 2;

CREATE TABLE catalog_metadata (
  singleton INTEGER NOT NULL CHECK (singleton = 1),
  schema_version INTEGER NOT NULL CHECK (schema_version = 2),
  locale TEXT NOT NULL CHECK (locale IN ('pt-BR','pt-PT','gn-PY','en-US','es-ES','fr-FR')),
  content_digest TEXT NOT NULL CHECK (length(content_digest) = 64 AND content_digest NOT GLOB '*[^0-9a-f]*'),
  PRIMARY KEY (singleton)
) STRICT, WITHOUT ROWID;

CREATE TABLE profiles (
  profile TEXT NOT NULL,
  schema_version INTEGER NOT NULL CHECK (schema_version = 1),
  PRIMARY KEY (profile, schema_version)
) STRICT, WITHOUT ROWID;

CREATE TABLE content_licenses (
  source_root TEXT NOT NULL,
  spdx TEXT NOT NULL,
  url TEXT NOT NULL,
  notice TEXT NOT NULL,
  PRIMARY KEY (source_root),
  CHECK ((source_root IN ('knowledge-taxonomies','knowledge-test') AND spdx = 'CC-BY-SA-4.0' AND url = 'https://creativecommons.org/licenses/by-sa/4.0/') OR (source_root = 'knowledge' AND spdx = 'CC-BY-NC-SA-4.0' AND url = 'https://creativecommons.org/licenses/by-nc-sa/4.0/'))
) STRICT, WITHOUT ROWID;

CREATE TABLE entities (
  id TEXT NOT NULL CHECK (length(id) BETWEEN 1 AND 200 AND id NOT GLOB '*[^A-Za-z0-9._:-]*' AND substr(id,1,1) GLOB '[A-Za-z0-9]'),
  profile TEXT NOT NULL,
  schema_version INTEGER NOT NULL,
  source_root TEXT NOT NULL,
  name TEXT NOT NULL CHECK (length(name) > 0),
  normalized_name TEXT NOT NULL,
  summary TEXT,
  PRIMARY KEY (id),
  UNIQUE (id, profile),
  FOREIGN KEY (profile, schema_version) REFERENCES profiles (profile, schema_version) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (source_root) REFERENCES content_licenses (source_root) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE aliases (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  name TEXT NOT NULL,
  normalized_name TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE sources (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT,
  license_name TEXT,
  license_url TEXT,
  published TEXT,
  accessed TEXT,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  CHECK (license_url IS NULL OR license_name IS NOT NULL)
) STRICT, WITHOUT ROWID;

CREATE TABLE source_authors (
  entity_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  name TEXT NOT NULL,
  PRIMARY KEY (entity_id, source_id, position),
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE identifiers (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  system TEXT NOT NULL,
  value TEXT NOT NULL,
  version TEXT,
  source_id TEXT,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE external_matches (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  relation TEXT NOT NULL CHECK (relation IN ('exact','close','related')),
  system TEXT NOT NULL,
  value TEXT NOT NULL,
  version TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE numbers (
  value TEXT NOT NULL,
  coefficient TEXT NOT NULL,
  exponent INTEGER NOT NULL CHECK (exponent BETWEEN -10000 AND 10000),
  PRIMARY KEY (value),
  CHECK (length(coefficient) BETWEEN 1 AND 1001 AND length(ltrim(coefficient,'-')) BETWEEN 1 AND 1000 AND ltrim(coefficient,'-') NOT GLOB '*[^0-9]*' AND instr(substr(coefficient,2),'-') = 0),
  CHECK ((coefficient = '0' AND exponent = 0) OR (coefficient NOT IN ('0','-0') AND substr(ltrim(coefficient,'-'),1,1) <> '0' AND substr(coefficient,-1) <> '0')),
  CHECK (value = coefficient || 'e' || CAST(exponent AS TEXT))
) STRICT, WITHOUT ROWID;

CREATE TABLE vocabularies (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('knowledge.vocabulary') STORED,
  purpose TEXT NOT NULL,
  structure TEXT NOT NULL CHECK (structure IN ('list','tree')),
  selection_min TEXT NOT NULL,
  selection_max TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (selection_min) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (selection_max) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE vocabulary_scopes (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  scope TEXT NOT NULL,
  schema_version INTEGER NOT NULL CHECK (schema_version = 1),
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES vocabularies (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (scope, schema_version) REFERENCES profiles (profile, schema_version) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE concepts (
  vocabulary_id TEXT NOT NULL,
  id TEXT NOT NULL,
  parent_id TEXT,
  position INTEGER NOT NULL CHECK (position >= 0),
  role TEXT NOT NULL CHECK (role IN ('concept','group')),
  name TEXT NOT NULL,
  PRIMARY KEY (vocabulary_id, id),
  FOREIGN KEY (vocabulary_id) REFERENCES vocabularies (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (vocabulary_id, parent_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE concept_aliases (
  vocabulary_id TEXT NOT NULL,
  concept_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  name TEXT NOT NULL,
  PRIMARY KEY (vocabulary_id, concept_id, position),
  FOREIGN KEY (vocabulary_id, concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE concept_matches (
  vocabulary_id TEXT NOT NULL,
  concept_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  relation TEXT NOT NULL CHECK (relation IN ('exactMatch','closeMatch','relatedMatch')),
  target_vocabulary_id TEXT NOT NULL,
  target_concept_id TEXT NOT NULL,
  PRIMARY KEY (vocabulary_id, concept_id, position),
  FOREIGN KEY (vocabulary_id, concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (target_vocabulary_id, target_concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE selections (
  entity_id TEXT NOT NULL,
  field TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  vocabulary_id TEXT NOT NULL,
  source_id TEXT,
  context_scope TEXT,
  context_as_of TEXT,
  PRIMARY KEY (entity_id, field, position),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (vocabulary_id) REFERENCES vocabularies (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, field, position, vocabulary_id)
) STRICT, WITHOUT ROWID;

CREATE TABLE selection_concepts (
  entity_id TEXT NOT NULL,
  field TEXT NOT NULL,
  selection_position INTEGER NOT NULL,
  vocabulary_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  concept_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, field, selection_position, position),
  FOREIGN KEY (entity_id, field, selection_position, vocabulary_id) REFERENCES selections (entity_id, field, position, vocabulary_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (vocabulary_id, concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE selection_places (
  entity_id TEXT NOT NULL,
  field TEXT NOT NULL,
  selection_position INTEGER NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  place_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, field, selection_position, position),
  FOREIGN KEY (entity_id, field, selection_position) REFERENCES selections (entity_id, field, position) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE places (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('geo.place') STORED,
  kind TEXT NOT NULL CHECK (kind IN ('country','subdivision','region')),
  parent_id TEXT,
  latitude TEXT,
  longitude TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (parent_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (latitude) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (longitude) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((latitude IS NULL) = (longitude IS NULL))
) STRICT, WITHOUT ROWID;

CREATE TABLE life_taxa (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('life.taxon') STORED,
  scientific_name TEXT,
  rank TEXT,
  taxonomic_status TEXT,
  parent_id TEXT,
  accepted_id TEXT,
  name_source_id TEXT,
  nomenclatural_code TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (parent_id) REFERENCES life_taxa (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (accepted_id) REFERENCES life_taxa (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, name_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE breed_classifications (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('life.breed-classification') STORED,
  taxon_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (taxon_id) REFERENCES life_taxa (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE life_entries (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('life.entry') STORED,
  classification_id TEXT NOT NULL,
  classification_profile TEXT NOT NULL CHECK (classification_profile IN ('life.taxon','life.breed-classification')),
  parent_entry_id TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (classification_id, classification_profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (parent_entry_id) REFERENCES life_entries (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE life_origins (
  entity_id TEXT NOT NULL,
  status TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES life_entries (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE life_origin_places (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  place_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES life_origins (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE life_measurements (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  kind TEXT NOT NULL,
  min_value TEXT,
  max_value TEXT,
  unit TEXT NOT NULL,
  sex TEXT,
  life_stage TEXT,
  age_basis TEXT,
  age_unit TEXT,
  age_min TEXT,
  age_max TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES life_entries (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (min_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (max_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (age_min) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (age_max) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE substances (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('substance.definition') STORED,
  nature TEXT,
  composition_kind TEXT,
  definition_source_id TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, definition_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE substance_names (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  system TEXT NOT NULL,
  name TEXT NOT NULL,
  language TEXT,
  status TEXT,
  code TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE substance_classifications (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  system TEXT,
  code TEXT,
  version TEXT,
  source_id TEXT NOT NULL,
  concept_id TEXT,
  concept_profile TEXT CHECK (concept_profile IN ('knowledge.mesh-concept','substance.chebi-class')),
  relation TEXT,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (concept_id, concept_profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((system IS NOT NULL AND code IS NOT NULL AND version IS NOT NULL AND concept_id IS NULL AND concept_profile IS NULL AND relation IS NULL) OR (system IS NULL AND code IS NULL AND version IS NULL AND concept_id IS NOT NULL AND concept_profile IS NOT NULL AND relation IS NOT NULL))
) STRICT, WITHOUT ROWID;

CREATE TABLE substance_relationships (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  relation TEXT NOT NULL,
  substance_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (substance_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE mesh_concepts (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('knowledge.mesh-concept') STORED,
  code TEXT NOT NULL,
  version TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (code, version)
) STRICT, WITHOUT ROWID;

CREATE TABLE mesh_broaders (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  broader_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES mesh_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (broader_id) REFERENCES mesh_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, broader_id)
) STRICT, WITHOUT ROWID;

CREATE TABLE mesh_tree_numbers (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  tree_number TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES mesh_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, tree_number)
) STRICT, WITHOUT ROWID;

CREATE TABLE chebi_classes (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('substance.chebi-class') STORED,
  code TEXT NOT NULL,
  version TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('chemicalClass','role')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (code, version)
) STRICT, WITHOUT ROWID;

CREATE TABLE chebi_relations (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  relation TEXT NOT NULL CHECK (relation IN ('isA','hasRole')),
  target_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES chebi_classes (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (target_id) REFERENCES chebi_classes (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, relation, target_id)
) STRICT, WITHOUT ROWID;

CREATE TABLE conditions (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('condition.monograph') STORED,
  definition_source_id TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, definition_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE condition_taxa (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  role TEXT NOT NULL CHECK (role IN ('relevant','etiologicAgent')),
  taxon_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, role, position),
  FOREIGN KEY (entity_id) REFERENCES conditions (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (taxon_id) REFERENCES life_taxa (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE condition_substances (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  substance_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES conditions (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (substance_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE condition_mesh (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  concept_id TEXT NOT NULL,
  relation TEXT NOT NULL CHECK (relation = 'classifiedAs'),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES conditions (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (concept_id) REFERENCES mesh_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE organizations (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('catalog.organization') STORED,
  definition_source_id TEXT,
  website TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, definition_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE organization_contacts (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  purpose TEXT NOT NULL,
  email TEXT,
  telephone TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK (email IS NOT NULL OR telephone IS NOT NULL)
) STRICT, WITHOUT ROWID;

CREATE TABLE organization_places (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  role TEXT NOT NULL CHECK (role IN ('location','serviceArea')),
  place_id TEXT NOT NULL,
  address TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, role, position),
  FOREIGN KEY (entity_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE products (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('catalog.product') STORED,
  kind TEXT NOT NULL CHECK (kind IN ('general','medicinal')),
  definition_source_id TEXT,
  content_unit TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, definition_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_organizations (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  organization_id TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('manufacturer','brandOwner','distributor')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_taxa (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  taxon_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (taxon_id) REFERENCES life_taxa (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_targets (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  target_id TEXT,
  target_profile TEXT CHECK (target_profile IN ('life.taxon','condition.monograph')),
  vocabulary_id TEXT,
  purpose TEXT CHECK (purpose IN ('prevents','treats','controls')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (target_id, target_profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (vocabulary_id) REFERENCES vocabularies (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((target_id IS NOT NULL AND target_profile IS NOT NULL AND vocabulary_id IS NULL) OR (target_id IS NULL AND target_profile IS NULL AND vocabulary_id IS NOT NULL)),
  UNIQUE (entity_id, position, vocabulary_id)
) STRICT, WITHOUT ROWID;

CREATE TABLE product_target_concepts (
  entity_id TEXT NOT NULL,
  target_position INTEGER NOT NULL,
  vocabulary_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  concept_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, target_position, position),
  FOREIGN KEY (entity_id, target_position, vocabulary_id) REFERENCES product_targets (entity_id, position, vocabulary_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (vocabulary_id, concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_formulations (
  entity_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_components (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  substance_id TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('active','excipient','adjuvant')),
  source_id TEXT NOT NULL,
  numerator TEXT,
  numerator_unit TEXT,
  denominator TEXT,
  denominator_unit TEXT,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES product_formulations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, position),
  FOREIGN KEY (substance_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (numerator) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (denominator) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((numerator IS NULL AND numerator_unit IS NULL AND denominator IS NULL AND denominator_unit IS NULL) OR (numerator IS NOT NULL AND numerator_unit IS NOT NULL AND denominator IS NOT NULL AND denominator_unit IS NOT NULL))
) STRICT, WITHOUT ROWID;

CREATE TABLE product_presentations (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  name TEXT NOT NULL,
  package_count TEXT NOT NULL,
  content_value TEXT NOT NULL,
  content_unit TEXT NOT NULL,
  source_id TEXT NOT NULL,
  gtin TEXT,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, position),
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (package_count) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (content_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE presentation_availability (
  entity_id TEXT NOT NULL,
  presentation_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  place_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('marketed','discontinued','unavailable')),
  as_of TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, presentation_id, position),
  FOREIGN KEY (entity_id, presentation_id) REFERENCES product_presentations (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_authorizations (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  identifier_system TEXT NOT NULL,
  identifier_value TEXT NOT NULL,
  identifier_version TEXT,
  authority_id TEXT NOT NULL,
  holder_id TEXT NOT NULL,
  jurisdiction_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, position),
  FOREIGN KEY (authority_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (holder_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (jurisdiction_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE authorization_presentations (
  entity_id TEXT NOT NULL,
  authorization_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  presentation_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, authorization_id, position),
  FOREIGN KEY (entity_id, authorization_id) REFERENCES product_authorizations (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, presentation_id) REFERENCES product_presentations (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_market_areas (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  place_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_life_stages (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  stage TEXT NOT NULL CHECK (stage IN ('neonate','juvenile','adult','senior')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_spectra (
  entity_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('broad','narrow')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE regulatory_concepts (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('catalog.regulatory-concept') STORED,
  system TEXT NOT NULL,
  code TEXT NOT NULL,
  code_origin TEXT NOT NULL CHECK (code_origin IN ('official','local')),
  version TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('supplyStatus','controlSchedule','prescriptionRequirement','useRestriction')),
  authority_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  assignment_mode TEXT NOT NULL CHECK (assignment_mode IN ('direct','presentationSummary')),
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (authority_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (system, code, version)
) STRICT, WITHOUT ROWID;

CREATE TABLE regulatory_jurisdictions (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  place_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES regulatory_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (place_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE regulatory_broaders (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  broader_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES regulatory_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (broader_id) REFERENCES regulatory_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE product_regulatory (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  concept_id TEXT NOT NULL,
  jurisdiction_id TEXT NOT NULL,
  authority_id TEXT NOT NULL,
  as_of TEXT NOT NULL,
  source_id TEXT NOT NULL,
  scope TEXT NOT NULL CHECK (scope IN ('product','presentations')),
  authorization_id TEXT,
  valid_from TEXT,
  valid_until TEXT,
  notes TEXT,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (concept_id) REFERENCES regulatory_concepts (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (jurisdiction_id) REFERENCES places (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (authority_id) REFERENCES organizations (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, authorization_id) REFERENCES product_authorizations (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE regulatory_presentations (
  entity_id TEXT NOT NULL,
  regulatory_position INTEGER NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  presentation_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, regulatory_position, position),
  FOREIGN KEY (entity_id, regulatory_position) REFERENCES product_regulatory (entity_id, position) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, presentation_id) REFERENCES product_presentations (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocols (
  entity_id TEXT NOT NULL,
  profile TEXT GENERATED ALWAYS AS ('clinical.protocol') STORED,
  kind TEXT CHECK (kind IN ('vaccine','antiparasitic')),
  definition_source_id TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id, profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, definition_source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_applicability (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  subject_id TEXT NOT NULL,
  subject_profile TEXT NOT NULL CHECK (subject_profile IN ('life.taxon','life.entry')),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (subject_id, subject_profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_product_options (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  product_id TEXT NOT NULL,
  presentation_id TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (product_id) REFERENCES products (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (product_id, presentation_id) REFERENCES product_presentations (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_substance_options (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  substance_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (substance_id) REFERENCES substances (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_indications (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  condition_id TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (condition_id) REFERENCES conditions (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_starts (
  entity_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('onUse','age','condition')),
  age_basis TEXT,
  age_unit TEXT,
  age_min TEXT,
  age_max TEXT,
  condition_id TEXT,
  source_id TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (condition_id) REFERENCES conditions (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (age_min) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (age_max) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_steps (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  kind TEXT CHECK (kind IN ('initial','continuation','booster')),
  name TEXT NOT NULL,
  summary TEXT,
  source_id TEXT,
  interval_basis TEXT,
  interval_unit TEXT,
  interval_value TEXT,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, position),
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (interval_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((interval_basis IS NULL AND interval_unit IS NULL) OR (interval_basis = 'calendar' AND interval_unit IN ('day','week','month','year')) OR (interval_basis = 'elapsed' AND interval_unit IN ('s','min','h','d'))),
  CHECK ((interval_value IS NULL AND interval_basis IS NULL AND interval_unit IS NULL) OR (interval_value IS NOT NULL AND interval_basis IS NOT NULL AND interval_unit IS NOT NULL))
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_dosages (
  entity_id TEXT NOT NULL,
  step_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  target_id TEXT NOT NULL,
  target_profile TEXT NOT NULL CHECK (target_profile IN ('catalog.product','substance.definition')),
  amount_value TEXT NOT NULL,
  amount_unit TEXT NOT NULL,
  per_body_mass_value TEXT,
  per_body_mass_unit TEXT,
  route_vocabulary_id TEXT,
  route_concept_id TEXT,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, step_id, position),
  FOREIGN KEY (entity_id, step_id) REFERENCES protocol_steps (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (target_id, target_profile) REFERENCES entities (id, profile) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (amount_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (per_body_mass_value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (route_vocabulary_id, route_concept_id) REFERENCES concepts (vocabulary_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((route_vocabulary_id IS NULL) = (route_concept_id IS NULL)),
  CHECK ((per_body_mass_value IS NULL) = (per_body_mass_unit IS NULL))
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_endings (
  entity_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('stop','repeat')),
  from_step_id TEXT,
  mode TEXT CHECK (mode IN ('continuous','finite')),
  additional_cycles TEXT,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, from_step_id) REFERENCES protocol_steps (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (additional_cycles) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((kind = 'stop' AND from_step_id IS NULL AND mode IS NULL AND additional_cycles IS NULL) OR (kind = 'repeat' AND from_step_id IS NOT NULL AND ((mode = 'continuous' AND additional_cycles IS NULL) OR (mode = 'finite' AND additional_cycles IS NOT NULL))))
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_durations (
  entity_id TEXT NOT NULL,
  basis TEXT NOT NULL,
  unit TEXT NOT NULL,
  value TEXT NOT NULL,
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (value) REFERENCES numbers (value) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((basis IS NULL AND unit IS NULL) OR (basis = 'calendar' AND unit IN ('day','week','month','year')) OR (basis = 'elapsed' AND unit IN ('s','min','h','d')))
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_reviews (
  entity_id TEXT NOT NULL,
  reviewer TEXT NOT NULL,
  reviewed_on TEXT NOT NULL,
  PRIMARY KEY (entity_id),
  FOREIGN KEY (entity_id) REFERENCES protocols (entity_id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE protocol_review_sources (
  entity_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, position),
  FOREIGN KEY (entity_id) REFERENCES protocol_reviews (entity_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE documents (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  locale TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('draft','reviewed')),
  markdown TEXT NOT NULL,
  html TEXT NOT NULL,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE document_sections (
  entity_id TEXT NOT NULL,
  document_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  title TEXT NOT NULL,
  markdown TEXT NOT NULL,
  html TEXT NOT NULL,
  PRIMARY KEY (entity_id, document_id, id),
  FOREIGN KEY (entity_id, document_id) REFERENCES documents (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, document_id, position)
) STRICT, WITHOUT ROWID;

CREATE TABLE section_sources (
  entity_id TEXT NOT NULL,
  document_id TEXT NOT NULL,
  section_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, document_id, section_id, position),
  FOREIGN KEY (entity_id, document_id, section_id) REFERENCES document_sections (entity_id, document_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE resources (
  entity_id TEXT NOT NULL,
  id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  kind TEXT NOT NULL,
  use TEXT NOT NULL,
  alt TEXT NOT NULL,
  caption TEXT,
  license_name TEXT NOT NULL,
  license_url TEXT,
  PRIMARY KEY (entity_id, id),
  FOREIGN KEY (entity_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE (entity_id, position)
) STRICT, WITHOUT ROWID;

CREATE TABLE resource_creators (
  entity_id TEXT NOT NULL,
  resource_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  name TEXT NOT NULL,
  PRIMARY KEY (entity_id, resource_id, position),
  FOREIGN KEY (entity_id, resource_id) REFERENCES resources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE resource_sources (
  entity_id TEXT NOT NULL,
  resource_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  source_id TEXT NOT NULL,
  PRIMARY KEY (entity_id, resource_id, position),
  FOREIGN KEY (entity_id, resource_id) REFERENCES resources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE media_objects (
  sha256 TEXT NOT NULL CHECK (length(sha256) = 64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  bytes INTEGER NOT NULL CHECK (bytes BETWEEN 0 AND 8589934592),
  PRIMARY KEY (sha256)
) STRICT, WITHOUT ROWID;

CREATE TABLE resource_variants (
  entity_id TEXT NOT NULL,
  resource_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  locale TEXT,
  mime_type TEXT NOT NULL,
  sha256 TEXT NOT NULL,
  PRIMARY KEY (entity_id, resource_id, position),
  FOREIGN KEY (entity_id, resource_id) REFERENCES resources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (sha256) REFERENCES media_objects (sha256) DEFERRABLE INITIALLY DEFERRED
) STRICT, WITHOUT ROWID;

CREATE TABLE document_references (
  entity_id TEXT NOT NULL,
  document_id TEXT NOT NULL,
  position INTEGER NOT NULL CHECK (position >= 0),
  kind TEXT NOT NULL CHECK (kind IN ('entity','source','section','resource','external')),
  target_id TEXT,
  source_id TEXT,
  section_id TEXT,
  resource_id TEXT,
  url TEXT,
  PRIMARY KEY (entity_id, document_id, position),
  FOREIGN KEY (entity_id, document_id) REFERENCES documents (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (target_id) REFERENCES entities (id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, source_id) REFERENCES sources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, document_id, section_id) REFERENCES document_sections (entity_id, document_id, id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (entity_id, resource_id) REFERENCES resources (entity_id, id) DEFERRABLE INITIALLY DEFERRED,
  CHECK ((kind = 'entity' AND target_id IS NOT NULL AND source_id IS NULL AND section_id IS NULL AND resource_id IS NULL AND url IS NULL) OR (kind = 'source' AND target_id IS NULL AND source_id IS NOT NULL AND section_id IS NULL AND resource_id IS NULL AND url IS NULL) OR (kind = 'section' AND target_id IS NULL AND source_id IS NULL AND section_id IS NOT NULL AND resource_id IS NULL AND url IS NULL) OR (kind = 'resource' AND target_id IS NULL AND source_id IS NULL AND section_id IS NULL AND resource_id IS NOT NULL AND url IS NULL) OR (kind = 'external' AND target_id IS NULL AND source_id IS NULL AND section_id IS NULL AND resource_id IS NULL AND url IS NOT NULL))
) STRICT, WITHOUT ROWID;

INSERT INTO profiles (profile, schema_version) VALUES
  ('knowledge.vocabulary', 1),
  ('geo.place', 1),
  ('life.taxon', 1),
  ('life.breed-classification', 1),
  ('life.entry', 1),
  ('substance.definition', 1),
  ('condition.monograph', 1),
  ('catalog.organization', 1),
  ('catalog.product', 1),
  ('clinical.protocol', 1),
  ('knowledge.mesh-concept', 1),
  ('substance.chebi-class', 1),
  ('catalog.regulatory-concept', 1);

CREATE INDEX entity_search ON entities (profile, normalized_name, id);
CREATE INDEX entity_alias_search ON aliases (normalized_name, entity_id);
CREATE INDEX taxon_children ON life_taxa (parent_id, entity_id);
CREATE INDEX classified_life ON life_entries (classification_id, entity_id);
CREATE INDEX life_entry_children ON life_entries (parent_entry_id, entity_id);
CREATE INDEX mesh_children ON mesh_broaders (broader_id, entity_id);
CREATE INDEX chebi_children ON chebi_relations (target_id, relation, entity_id);
CREATE INDEX concept_selection ON selection_concepts (vocabulary_id, concept_id, entity_id);
CREATE INDEX product_substance ON product_components (substance_id, entity_id);
CREATE INDEX product_organization ON product_organizations (organization_id, role, entity_id);
CREATE INDEX product_taxon ON product_taxa (taxon_id, entity_id);
CREATE INDEX condition_taxon ON condition_taxa (taxon_id, role, entity_id);
CREATE INDEX condition_mesh_lookup ON condition_mesh (concept_id, entity_id);
CREATE INDEX substance_class ON substance_classifications (concept_id, entity_id);
CREATE INDEX regulatory_product ON product_regulatory (jurisdiction_id, concept_id, entity_id);
CREATE INDEX protocol_subject ON protocol_applicability (subject_id, entity_id);
CREATE INDEX resource_object ON resource_variants (sha256, entity_id, resource_id);
CREATE UNIQUE INDEX concept_sibling_order ON concepts (vocabulary_id, coalesce(parent_id,''), position);

CREATE TRIGGER document_locale BEFORE INSERT ON documents
WHEN NOT EXISTS (SELECT 1 FROM catalog_metadata WHERE singleton = 1 AND locale = NEW.locale)
BEGIN SELECT RAISE(ABORT, 'document locale differs from catalog'); END;
CREATE TRIGGER document_locale_update BEFORE UPDATE OF locale ON documents
WHEN NOT EXISTS (SELECT 1 FROM catalog_metadata WHERE singleton = 1 AND locale = NEW.locale)
BEGIN SELECT RAISE(ABORT, 'document locale differs from catalog'); END;
CREATE TRIGGER variant_locale BEFORE INSERT ON resource_variants
WHEN NEW.locale IS NOT NULL AND NOT EXISTS (SELECT 1 FROM catalog_metadata WHERE singleton = 1 AND locale = NEW.locale)
BEGIN SELECT RAISE(ABORT, 'variant locale differs from catalog'); END;
CREATE TRIGGER variant_locale_update BEFORE UPDATE OF locale ON resource_variants
WHEN NEW.locale IS NOT NULL AND NOT EXISTS (SELECT 1 FROM catalog_metadata WHERE singleton = 1 AND locale = NEW.locale)
BEGIN SELECT RAISE(ABORT, 'variant locale differs from catalog'); END;
CREATE TRIGGER catalog_locale_update BEFORE UPDATE OF locale ON catalog_metadata
WHEN EXISTS (SELECT 1 FROM documents WHERE locale <> NEW.locale)
  OR EXISTS (SELECT 1 FROM resource_variants WHERE locale IS NOT NULL AND locale <> NEW.locale)
BEGIN SELECT RAISE(ABORT, 'catalog contains another locale'); END;
