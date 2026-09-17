mod common;
use serde_json::json;
use std::{fs, path::Path};
use tempfile::TempDir;
use workspace_validator::health;

#[test]
fn resolves_only_leaf_directories_directly_from_workspace_root() {
    let temp = TempDir::new().unwrap();
    fs::create_dir(temp.path().join("child")).unwrap();
    let mut value = common::base_config("rustc");
    value["suites"] = json!([
        {"id":"root.leaf","label":"Root leaf","description":"Root leaf suite.","checks":["fixture.check"]},
        {"id":"child.leaf","label":"Child leaf","description":"Child leaf suite.","workingDirectory":"child","checks":["fixture.check"]},
        {"id":"nested","label":"Nested","description":"Nested composite.","suites":["child.leaf"]},
        {"id":"all","label":"All","description":"Composite suite.","suites":["root.leaf","nested"]}
    ]);
    let loaded = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    assert_eq!(loaded.leaf_directories["root.leaf"].relative, ".");
    assert_eq!(loaded.leaf_directories["child.leaf"].relative, "child");
    assert_eq!(loaded.leaf_directories.len(), 2);
    let plan = workspace_validator::plan::suite(&loaded, None).unwrap();
    assert_eq!(
        plan.suites
            .iter()
            .find(|v| v.id == "child.leaf")
            .unwrap()
            .level,
        0
    );
    assert_eq!(plan.suites.iter().find(|v| v.id == "all").unwrap().level, 2);
}

#[test]
fn rejects_v2_directories_outside_leaf_invalid_shapes_and_cycles() {
    let temp = TempDir::new().unwrap();
    let mut v2 = common::base_config("rustc");
    v2["schemaVersion"] = json!(2);
    assert!(health::load(Some(&common::write_config(temp.path(), &v2)), temp.path()).is_err());
    let mut check_dir = common::base_config("rustc");
    check_dir["checks"][0]["workingDirectory"] = json!(".");
    assert!(health::load(
        Some(&common::write_config(temp.path(), &check_dir)),
        temp.path()
    )
    .is_err());
    let mut composite_dir = common::base_config("rustc");
    composite_dir["suites"] = json!([
        {"id":"leaf","label":"Leaf","description":"Leaf.","checks":["fixture.check"]},
        {"id":"all","label":"All","description":"All.","workingDirectory":".","suites":["leaf"]}
    ]);
    assert!(health::load(
        Some(&common::write_config(temp.path(), &composite_dir)),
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
fn allows_different_leaf_contexts_and_shared_leaf_without_parent_conflicts() {
    let temp = TempDir::new().unwrap();
    fs::create_dir(temp.path().join("a")).unwrap();
    fs::create_dir(temp.path().join("b")).unwrap();
    let mut value = common::base_config("rustc");
    value["suites"] = json!([
        {"id":"shared","label":"Shared","description":"Shared.","checks":["fixture.check"]},
        {"id":"leaf.a","label":"Leaf A","description":"Leaf A.","workingDirectory":"a","checks":["fixture.check"]},
        {"id":"leaf.b","label":"Leaf B","description":"Leaf B.","workingDirectory":"b","checks":["fixture.check"]},
        {"id":"a","label":"A","description":"A.","suites":["shared","leaf.a"]},
        {"id":"b","label":"B","description":"B.","suites":["shared","leaf.b"]},
        {"id":"all","label":"All","description":"All.","suites":["a","b"]}
    ]);
    let loaded = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    assert_eq!(loaded.leaf_directories["shared"].relative, ".");
    assert_eq!(loaded.leaf_directories["leaf.a"].relative, "a");
    assert_eq!(loaded.leaf_directories["leaf.b"].relative, "b");
}

#[test]
fn rejects_unsafe_missing_and_non_directory_leaf_paths() {
    let temp = TempDir::new().unwrap();
    fs::write(temp.path().join("file"), "not a directory").unwrap();
    for invalid in [
        json!(""),
        json!("missing"),
        json!("file"),
        json!("../outside"),
        json!(temp.path()),
    ] {
        let mut value = common::base_config("rustc");
        value["suites"][0]["workingDirectory"] = invalid;
        assert!(health::load(
            Some(&common::write_config(temp.path(), &value)),
            temp.path()
        )
        .is_err());
    }
}

#[cfg(unix)]
#[test]
fn rejects_leaf_symlink_that_escapes_workspace_root() {
    use std::os::unix::fs::symlink;

    let temp = TempDir::new().unwrap();
    let outside = TempDir::new().unwrap();
    symlink(outside.path(), temp.path().join("outside-link")).unwrap();
    let mut value = common::base_config("rustc");
    value["suites"][0]["workingDirectory"] = json!(Path::new("outside-link"));
    assert!(health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path()
    )
    .is_err());
}

#[test]
fn plans_each_suite_once_in_a_highly_convergent_dag() {
    let temp = TempDir::new().unwrap();
    let mut value = common::base_config("rustc");
    value["defaultSuite"] = "root".into();
    let depth = 16;
    let mut suites = vec![json!({
        "id":"leaf","label":"Leaf","description":"Shared leaf.","checks":["fixture.check"]
    })];
    for level in (0..depth).rev() {
        let children = if level + 1 == depth {
            json!(["leaf"])
        } else {
            json!([
                format!("layer{}.a", level + 1),
                format!("layer{}.b", level + 1)
            ])
        };
        suites.push(json!({
            "id":format!("layer{level}.a"),"label":"Layer A","description":"Convergent branch.","suites":children
        }));
        suites.push(json!({
            "id":format!("layer{level}.b"),"label":"Layer B","description":"Convergent branch.","suites":children
        }));
    }
    suites.push(json!({
        "id":"root","label":"Root","description":"Root suite.","suites":["layer0.a","layer0.b"]
    }));
    value["suites"] = serde_json::Value::Array(suites);
    let validated = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = workspace_validator::plan::suite(&validated, None).unwrap();
    let ids = plan
        .suites
        .iter()
        .map(|suite| suite.id.as_str())
        .collect::<std::collections::BTreeSet<_>>();
    assert_eq!(ids.len(), 2 * depth + 2);
    assert_eq!(plan.suites.len(), ids.len());
    assert_eq!(plan.check_executions.len(), 1);
}
