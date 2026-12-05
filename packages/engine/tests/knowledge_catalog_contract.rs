use rusqlite::{params, Connection, Error, ErrorCode};

const CATALOG_DDL: &str = include_str!("../../../apps/hub-server/contracts/catalog.sql");
const COMPOSED_CATALOG_DDL: &str =
    include_str!("../../../docs/plans/knowledge-server/contracts/catalog.sql");
const COMPOSED_MATRIX: &str =
    include_str!("../../../docs/plans/knowledge-server/contracts/catalog-fields.json");

fn catalog() -> Connection {
    let connection = Connection::open_in_memory().expect("open native SQLite");
    connection
        .execute_batch(CATALOG_DDL)
        .expect("public DDL must work in the engine SQLite");
    connection
}

fn assert_constraint(result: Result<usize, Error>) {
    let error = result.expect_err("invalid catalog data must be rejected");
    assert_eq!(
        error.sqlite_error_code(),
        Some(ErrorCode::ConstraintViolation)
    );
}

#[test]
fn public_catalog_ddl_is_readable_by_the_engine_sqlite() {
    let connection = catalog();
    connection
        .execute(
            "INSERT INTO catalog_metadata VALUES (1, 1, ?1, ?2)",
            params!["pt-BR", "a".repeat(64)],
        )
        .expect("store locale and logical content digest");
    let locale: String = connection
        .query_row("SELECT locale FROM catalog_metadata", [], |row| row.get(0))
        .expect("read the generated catalog metadata");
    assert_eq!(locale, "pt-BR");
    let application_id: i64 = connection
        .query_row("PRAGMA application_id", [], |row| row.get(0))
        .expect("read SQLite application identity");
    assert_eq!(application_id, 1_447_384_139);
    let integrity: String = connection
        .query_row("PRAGMA integrity_check", [], |row| row.get(0))
        .expect("check SQLite integrity");
    assert_eq!(integrity, "ok");
    assert_constraint(connection.execute(
        "INSERT INTO catalog_metadata VALUES (2, 1, 'pt-BR', ?1)",
        ["b".repeat(64)],
    ));
    assert_constraint(connection.execute(
        "INSERT INTO entities (id, kind, status, name, normalized_name)
         VALUES (NULL, 'product', 'active', 'Produto', 'produto')",
        [],
    ));
}

#[test]
fn public_catalog_preserves_distinct_ids_and_rejects_invalid_relationships() {
    let connection = catalog();
    connection
        .execute_batch(
            "INSERT INTO taxonomies VALUES ('product-types', 'product', 'type', 'Produtos');
             INSERT INTO terms (id, taxonomy_id, parent_id, position, label)
             VALUES ('product:medication', 'product-types', NULL, 0, 'Medicamento');
             INSERT INTO entities (id, kind, status, name, normalized_name) VALUES
               ('a25157b1-925c-4f61-aa2f-c3c3db3213de', 'product', 'active', 'Mesmo nome', 'mesmo nome'),
               ('e63d3560-a77e-41ed-9f40-632ebcecc7f4', 'product', 'inactive', 'Mesmo nome', 'mesmo nome');
             INSERT INTO products (id, type_term_id) VALUES
               ('a25157b1-925c-4f61-aa2f-c3c3db3213de', 'product:medication'),
               ('e63d3560-a77e-41ed-9f40-632ebcecc7f4', 'product:medication');",
        )
        .expect("identity must not depend on localized display names or active status");
    assert_constraint(connection.execute(
        "INSERT INTO product_ingredients VALUES (?1, 'missing-ingredient', 0)",
        ["a25157b1-925c-4f61-aa2f-c3c3db3213de"],
    ));
    assert_constraint(connection.execute(
        "INSERT INTO manufacturers (id, type_term_id) VALUES (?1, 'product:medication')",
        ["a25157b1-925c-4f61-aa2f-c3c3db3213de"],
    ));
    assert_constraint(connection.execute(
        "INSERT INTO products (id, type_term_id) VALUES (?1, 'product:medication')",
        ["a25157b1-925c-4f61-aa2f-c3c3db3213de"],
    ));
    let mut check = connection
        .prepare("PRAGMA foreign_key_check")
        .expect("prepare relationship integrity check");
    let mut violations = check.query([]).expect("check relationships");
    assert!(violations.next().expect("read integrity result").is_none());
}

fn composed_catalog() -> Connection {
    let connection = Connection::open_in_memory().expect("open composed catalog SQLite");
    connection
        .execute_batch(COMPOSED_CATALOG_DDL)
        .expect("proposed DDL must work in native rusqlite");
    connection
}

#[test]
fn composed_ddl_and_all_consumer_queries_work_in_the_engine() {
    let connection = composed_catalog();
    let version: i64 = connection
        .query_row("PRAGMA user_version", [], |row| row.get(0))
        .expect("read proposed schema version");
    assert_eq!(version, 2);
    let profiles: i64 = connection
        .query_row("SELECT count(*) FROM profiles", [], |row| row.get(0))
        .expect("count the closed profile registry");
    assert_eq!(profiles, 13);
    let matrix: serde_json::Value =
        serde_json::from_str(COMPOSED_MATRIX).expect("parse query matrix");
    for query in matrix["queries"]
        .as_object()
        .expect("query registry")
        .values()
    {
        connection
            .prepare(query.as_str().expect("SQL query"))
            .expect("every proposed app query must compile in native SQLite");
    }
    let integrity: String = connection
        .query_row("PRAGMA integrity_check", [], |row| row.get(0))
        .expect("native integrity check");
    assert_eq!(integrity, "ok");
}

#[test]
fn composed_catalog_preserves_exact_decimal_text_and_refuses_numeric_coercion() {
    let connection = composed_catalog();
    let coefficient = "123456789".repeat(100);
    let value = format!("{coefficient}e-9999");
    connection
        .execute(
            "INSERT INTO numbers (value,coefficient,exponent) VALUES (?1,?2,-9999)",
            params![value, coefficient],
        )
        .expect("store exact decimal without f64 or i64");
    let actual: (String, String, i64, String) = connection
        .query_row(
            "SELECT value,coefficient,exponent,typeof(value) FROM numbers",
            [],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
        )
        .expect("read exact values and storage type");
    assert_eq!(actual, (value, coefficient, -9999, "text".into()));
    assert_constraint(connection.execute(
        "INSERT INTO numbers (value,coefficient,exponent) VALUES (?1,'1',-1)",
        [0.1_f64],
    ));
    assert_constraint(connection.execute(
        "INSERT INTO numbers (value,coefficient,exponent) VALUES ('10e0','10',0)",
        [],
    ));
}

#[test]
fn composed_profile_foreign_keys_and_local_ownership_are_enforced_natively() {
    let connection = composed_catalog();
    connection
        .execute_batch(
            "INSERT INTO content_licenses VALUES ('knowledge-test','CC-BY-SA-4.0',
             'https://creativecommons.org/licenses/by-sa/4.0/','Fixture rights');
             INSERT INTO entities VALUES ('product-a','catalog.product',1,'knowledge-test','Same','same',NULL);
             INSERT INTO entities VALUES ('product-b','catalog.product',1,'knowledge-test','Same','same',NULL);
             INSERT INTO products (entity_id,kind) VALUES ('product-a','general'),('product-b','general');
             INSERT INTO sources (entity_id,id,title) VALUES ('product-b','only-b','Owned source');",
        )
        .expect("distinct IDs can have identical names");
    assert_constraint(
        connection.execute("INSERT INTO life_taxa (entity_id) VALUES ('product-a')", []),
    );
    assert_constraint(connection.execute(
        "INSERT INTO product_spectra (entity_id,kind,source_id) VALUES ('product-a','broad','only-b')",
        [],
    ));
    assert_constraint(connection.execute(
        "INSERT INTO entities VALUES ('unknown','unknown.profile',1,'knowledge-test','Unknown','unknown',NULL)",
        [],
    ));
    let violations: i64 = connection
        .query_row("SELECT count(*) FROM pragma_foreign_key_check", [], |row| {
            row.get(0)
        })
        .expect("native FK audit");
    assert_eq!(violations, 0);
}
