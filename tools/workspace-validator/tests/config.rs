mod common;
use serde_json::json;
use std::fs;
use tempfile::TempDir;
use workspace_validator::health;

#[test]
fn validates_leaf_composite_inheritance_and_levels() {
    let temp = TempDir::new().unwrap();
    fs::create_dir(temp.path().join("child")).unwrap();
    let mut value = common::base_config("rustc");
    value["suites"] = json!([
        {"id":"leaf","label":"Leaf","description":"Leaf suite.","checks":["fixture.check"]},
        {"id":"all","label":"All","description":"Composite suite.","workingDirectory":"child","suites":["leaf"]}
    ]);
    let loaded = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    assert_eq!(loaded.directories["leaf"].relative, "child");
    let plan = workspace_validator::plan::suite(&loaded, None).unwrap();
    assert_eq!(
        plan.suites.iter().find(|v| v.id == "leaf").unwrap().level,
        0
    );
    assert_eq!(plan.suites.iter().find(|v| v.id == "all").unwrap().level, 1);
}

#[test]
fn rejects_v1_check_directories_invalid_shapes_and_cycles() {
    let temp = TempDir::new().unwrap();
    let mut check_dir = common::base_config("rustc");
    check_dir["checks"][0]["workingDirectory"] = json!(".");
    assert!(health::load(
        Some(&common::write_config(temp.path(), &check_dir)),
        temp.path()
    )
    .is_err());
    let mut both = common::base_config("rustc");
    both["suites"][0]["suites"] = json!(["all"]);
    assert!(health::load(Some(&common::write_config(temp.path(), &both)), temp.path()).is_err());
    let mut cycle = common::base_config("rustc");
    cycle["suites"] = json!([
        {"id":"all","label":"All","description":"All.","suites":["other"]},
        {"id":"other","label":"Other","description":"Other.","suites":["all"]}
    ]);
    assert!(health::load(
        Some(&common::write_config(temp.path(), &cycle)),
        temp.path()
    )
    .is_err());
}

#[test]
fn rejects_missing_or_late_leaf_dependency_and_reserved_id() {
    let temp = TempDir::new().unwrap();
    let mut value = common::base_config("rustc");
    value["checks"] = json!([
        {"id":"dependent","label":"Dependent","description":"Depends.","toolId":"fixture","args":[],"requiresTools":[],"dependsOn":["base"],"timeoutSeconds":5},
        {"id":"base","label":"Base","description":"Base.","toolId":"fixture","args":[],"requiresTools":[],"dependsOn":[],"timeoutSeconds":5}
    ]);
    value["suites"][0]["checks"] = json!(["dependent", "base"]);
    assert!(health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path()
    )
    .is_err());
    value["checks"][1]["id"] = json!("repository.integrity");
    value["suites"][0]["checks"] = json!(["repository.integrity", "dependent"]);
    assert!(health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path()
    )
    .is_err());
}

#[test]
fn rejects_conflicting_inheritance_but_accepts_explicit_shared_directory() {
    let temp = TempDir::new().unwrap();
    fs::create_dir(temp.path().join("a")).unwrap();
    fs::create_dir(temp.path().join("b")).unwrap();
    let mut value = common::base_config("rustc");
    value["suites"] = json!([
        {"id":"shared","label":"Shared","description":"Shared.","checks":["fixture.check"]},
        {"id":"a","label":"A","description":"A.","workingDirectory":"a","suites":["shared"]},
        {"id":"b","label":"B","description":"B.","workingDirectory":"b","suites":["shared"]},
        {"id":"all","label":"All","description":"All.","suites":["a","b"]}
    ]);
    assert!(health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path()
    )
    .is_err());
    value["suites"][0]["workingDirectory"] = json!(".");
    assert!(health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path()
    )
    .is_ok());
}
