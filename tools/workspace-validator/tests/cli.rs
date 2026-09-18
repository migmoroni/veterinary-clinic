mod common;
use serde_json::Value;
use std::{fs, process::Command};
use tempfile::TempDir;

#[test]
fn discovers_v4_config_and_emits_portable_json() {
    let temp = TempDir::new().unwrap();
    let validation = temp.path().join(".validation");
    let child = temp.path().join("nested");
    fs::create_dir_all(&validation).unwrap();
    fs::create_dir_all(&child).unwrap();
    let mut value = common::base_config("rustc");
    value["workspaceRoot"] = "..".into();
    value["checks"][0]["args"] = serde_json::json!(["--version"]);
    fs::write(
        validation.join("config.json"),
        serde_json::to_vec(&value).unwrap(),
    )
    .unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .args(["validate", "--format", "json"])
        .current_dir(child)
        .output()
        .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert!(output.stderr.is_empty());
    let report: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(report["schemaVersion"], 4);
    assert_eq!(report["workspaceRoot"], ".");
    assert_eq!(report["selection"]["kind"], "group");
    assert!(report["checks"][0].get("workingDirectory").is_none());
    assert_eq!(report["groups"][0]["id"], "all");
    assert_eq!(report["suites"][0]["workingDirectory"], ".");
}

#[test]
fn human_report_uses_group_suite_and_check_vocabulary() {
    let temp = TempDir::new().unwrap();
    let mut value = common::base_config("rustc");
    value["checks"][0]["args"] = serde_json::json!(["--version"]);
    let path = common::write_config(temp.path(), &value);
    let output = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .args(["validate", "--config"])
        .arg(path)
        .output()
        .unwrap();
    assert!(output.status.success());
    let stdout = String::from_utf8(output.stdout).unwrap();
    for expected in ["GROUP", "SUITE", "CHECK", "Counted outcomes"] {
        assert!(
            stdout.contains(expected),
            "missing {expected:?} in:\n{stdout}"
        );
    }
}

#[test]
fn config_validate_and_inspection_do_not_run_declared_tools() {
    let temp = TempDir::new().unwrap();
    let value = common::base_config("definitely-missing");
    let path = common::write_config(temp.path(), &value);
    let bin = env!("CARGO_BIN_EXE_workspace-validator");
    for args in [
        vec!["config", "validate", "--config"],
        vec!["list", "--tree", "--config"],
        vec!["explain", "group", "all", "--config"],
        vec!["explain", "suite", "fixture", "--config"],
        vec!["explain", "check", "fixture.check", "--config"],
    ] {
        let output = Command::new(bin).args(args).arg(&path).output().unwrap();
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
    }
}

#[test]
fn explain_suite_reports_membership_context_commands_and_tools() {
    let temp = TempDir::new().unwrap();
    fs::create_dir(temp.path().join("nested")).unwrap();
    let mut value = common::base_config("definitely-missing");
    value["defaultGroup"] = "root".into();
    value["suites"] = serde_json::json!([
        {"id":"shared","label":"Shared","description":"Shared suite.","workingDirectory":"nested","checks":["fixture.check"]}
    ]);
    value["groups"] = serde_json::json!([
        {"id":"branch.a","label":"Branch A","description":"First branch.","members":[{"kind":"suite","id":"shared"}]},
        {"id":"branch.b","label":"Branch B","description":"Second branch.","members":[{"kind":"suite","id":"shared"}]},
        {"id":"root","label":"Root","description":"Root group.","members":[{"kind":"group","id":"branch.a"},{"kind":"group","id":"branch.b"}]}
    ]);
    let path = common::write_config(temp.path(), &value);
    let output = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .args(["explain", "suite", "shared", "--config"])
        .arg(path)
        .output()
        .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let stdout = String::from_utf8(output.stdout).unwrap();
    for expected in [
        "SUITE shared",
        "Effective directory: nested",
        "GROUP root -> GROUP branch.a -> SUITE shared",
        "GROUP root -> GROUP branch.b -> SUITE shared",
        "shared / fixture.check @ nested",
        "Required tools:",
        "fixture: definitely-missing",
    ] {
        assert!(
            stdout.contains(expected),
            "missing {expected:?} in:\n{stdout}"
        );
    }
    assert!(!stdout.contains("Paths: Some"));
}

#[cfg(unix)]
#[test]
fn invalid_configuration_starts_no_tool_preflight() {
    let temp = TempDir::new().unwrap();
    let marker = temp.path().join("preflight-ran");
    let tool = temp.path().join("tool");
    common::executable(
        &tool,
        &format!("#!/bin/sh\ntouch {}\necho 1.0.0\n", marker.display()),
    );
    let mut value = common::base_config(&tool);
    value["suites"][0]["workingDirectory"] = "missing".into();
    let path = common::write_config(temp.path(), &value);
    let output = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .args(["validate", "--config"])
        .arg(path)
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(3));
    assert!(!marker.exists());
}

#[test]
fn invalid_configuration_and_usage_return_three() {
    let temp = TempDir::new().unwrap();
    let mut value = common::base_config("rustc");
    value["schemaVersion"] = 1.into();
    let path = common::write_config(temp.path(), &value);
    let status = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .args(["config", "validate", "--config"])
        .arg(path)
        .status()
        .unwrap();
    assert_eq!(status.code(), Some(3));
    let status = Command::new(env!("CARGO_BIN_EXE_workspace-validator"))
        .arg("unknown")
        .status()
        .unwrap();
    assert_eq!(status.code(), Some(3));
}
