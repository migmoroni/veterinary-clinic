CREATE TABLE src_product (
  id VARCHAR, status VARCHAR, typeTermId VARCHAR, regionIds VARCHAR[],
  manufacturerId VARCHAR, activeIngredientIds VARCHAR[], lifeStages VARCHAR[],
  treatmentKind VARCHAR, therapeuticSpectrum VARCHAR,
  regulatoryIdentifiers STRUCT(brazilMapa VARCHAR, unitedStatesNada VARCHAR,
    unitedStatesAnada VARCHAR, gtinEan VARCHAR)
);
CREATE TABLE src_manufacturer (
  id VARCHAR, status VARCHAR, typeTermId VARCHAR, regionIds VARCHAR[], website VARCHAR
);
CREATE TABLE src_active_ingredient (
  id VARCHAR, status VARCHAR, typeTermId VARCHAR, regionIds VARCHAR[],
  scientificName VARCHAR, casNumber VARCHAR, atcVetCode VARCHAR, denominationStandards VARCHAR[]
);
CREATE TABLE src_condition (
  id VARCHAR, status VARCHAR, typeTermId VARCHAR, regionIds VARCHAR[]
);
CREATE TABLE src_life (
  id VARCHAR, status VARCHAR, taxonId VARCHAR, sizeTermId VARCHAR, originPlaceIds VARCHAR[]
);
CREATE TABLE src_life_metric (
  lifeId VARCHAR, sex VARCHAR, stage VARCHAR, periodUnit VARCHAR,
  periodMin DOUBLE, periodMax DOUBLE, liveWeightKgMin DOUBLE, liveWeightKgMax DOUBLE,
  leanWeightKgMin DOUBLE, leanWeightKgMax DOUBLE, heightCmMin DOUBLE, heightCmMax DOUBLE
);
CREATE TABLE src_place (
  id VARCHAR, status VARCHAR, placeType VARCHAR, parentId VARCHAR, countryCodes VARCHAR[],
  latitude DOUBLE, longitude DOUBLE
);
CREATE TABLE src_protocol (
  id VARCHAR, status VARCHAR, kind VARCHAR, productIds VARCHAR[],
  doses STRUCT(id VARCHAR, label MAP(VARCHAR, VARCHAR), validityValue BIGINT, validityUnit VARCHAR)[]
);
CREATE TABLE src_taxonomy (
  id VARCHAR, domain VARCHAR, purpose VARCHAR, labels MAP(VARCHAR, VARCHAR)
);
CREATE TABLE src_term (
  id VARCHAR, taxonomyId VARCHAR, parentId VARCHAR, position BIGINT, rank VARCHAR,
  maxSelections BIGINT, labels MAP(VARCHAR, VARCHAR)
);
CREATE TABLE src_translation (
  entityId VARCHAR, locale VARCHAR, name VARCHAR, aliases VARCHAR[], summary VARCHAR
);
CREATE TABLE src_association (
  entityId VARCHAR, termId VARCHAR, relation VARCHAR, position BIGINT
);
CREATE TABLE build_locale (locale VARCHAR NOT NULL);
