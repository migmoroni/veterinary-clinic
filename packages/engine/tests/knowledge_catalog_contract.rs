use rusqlite::{params, Connection, Error, ErrorCode};

const CATALOG_DDL: &str = include_str!("../../../apps/hub-server/contracts/catalog.sql");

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
