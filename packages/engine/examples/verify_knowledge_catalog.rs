use rusqlite::{Connection, OpenFlags};
use serde_json::{json, Value};
use std::error::Error;
use std::path::Path;

fn inspect(path: &Path) -> Result<Value, Box<dyn Error>> {
    let connection = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let integrity: String = connection.query_row("PRAGMA integrity_check", [], |row| row.get(0))?;
    if integrity != "ok" {
        return Err("catalog integrity check failed".into());
    }
    let mut foreign_keys = connection.prepare("PRAGMA foreign_key_check")?;
    if foreign_keys.query([])?.next()?.is_some() {
        return Err("catalog contains a broken relationship".into());
    }
    let (locale, digest): (String, String) = connection.query_row(
        "SELECT locale, content_digest FROM catalog_metadata WHERE singleton = 1",
        [],
        |row| Ok((row.get(0)?, row.get(1)?)),
    )?;
    let mut products = connection.prepare(
        "SELECT p.id, m.id, i.id, e.name FROM products p
         JOIN entities e ON e.id = p.id
         JOIN manufacturers m ON m.id = p.manufacturer_id
         JOIN product_ingredients pi ON pi.product_id = p.id
         JOIN active_ingredients i ON i.id = pi.ingredient_id ORDER BY p.id, pi.position",
    )?;
    let relations = products
        .query_map([], |row| {
            Ok(json!({
                "productId": row.get::<_, String>(0)?,
                "manufacturerId": row.get::<_, String>(1)?,
                "ingredientId": row.get::<_, String>(2)?,
                "name": row.get::<_, String>(3)?,
            }))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    let mut indexes = connection.prepare("PRAGMA index_list(products)")?;
    let index_names = indexes
        .query_map([], |row| row.get::<_, String>(1))?
        .collect::<Result<Vec<_>, _>>()?;
    let weight: Option<f64> = connection.query_row(
        "SELECT min(live_weight_kg_min) FROM life_metrics",
        [],
        |row| row.get(0),
    )?;
    let mut documents = connection.prepare(
        "SELECT s.id, s.title, d.markdown, d.html FROM sections s
         JOIN documents d ON d.section_id = s.id ORDER BY s.id",
    )?;
    let document_rows = documents
        .query_map([], |row| {
            Ok(json!({
                "sectionId": row.get::<_, String>(0)?,
                "title": row.get::<_, String>(1)?,
                "markdown": row.get::<_, String>(2)?,
                "html": row.get::<_, String>(3)?,
            }))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    let mut media = connection.prepare(
        "SELECT m.id, m.asset_key, a.sha256, a.object_path, m.caption, m.alt FROM media m
         JOIN assets a ON a.asset_key = m.asset_key ORDER BY m.id",
    )?;
    let media_rows = media
        .query_map([], |row| {
            Ok(json!({
                "id": row.get::<_, String>(0)?,
                "assetKey": row.get::<_, String>(1)?,
                "sha256": row.get::<_, String>(2)?,
                "objectPath": row.get::<_, String>(3)?,
                "caption": row.get::<_, String>(4)?,
                "alt": row.get::<_, String>(5)?,
            }))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(
        json!({"locale": locale, "contentDigest": digest, "relations": relations,
        "indexes": index_names, "minWeightKg": weight,
        "documents": document_rows, "media": media_rows}),
    )
}

fn main() -> Result<(), Box<dyn Error>> {
    let paths = std::env::args_os().skip(1).collect::<Vec<_>>();
    if paths.is_empty() {
        return Err("provide at least one catalog SQLite path".into());
    }
    let results = paths
        .iter()
        .map(|path| inspect(Path::new(path)))
        .collect::<Result<Vec<_>, _>>()?;
    println!("{}", serde_json::to_string(&results)?);
    Ok(())
}
