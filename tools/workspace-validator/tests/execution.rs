#![cfg(unix)]
mod common;
use serde_json::json;
use std::{
    fs,
    sync::{atomic::AtomicBool, Arc},
};
use tempfile::TempDir;
use workspace_validator::{
    health,
    model::{
        CheckContext, CheckExecutionResult, OverallResult, Status, SuiteResult, ValidationSelection,
    },
    plan::{self, PlannedSuite},
    progress::ProgressReporter,
    runner,
};

#[derive(Default)]
struct Recorder(Vec<String>);

impl ProgressReporter for Recorder {
    fn validation_started(&mut self, _: &ValidationSelection) {
        self.0.push("validation".into());
    }
    fn suite_started(&mut self, _: &[String], suite: &PlannedSuite, _: usize) {
        self.0.push(format!("start:{}", suite.id));
    }
    fn suite_reused(&mut self, _: &[String], suite: &PlannedSuite, _: &SuiteResult) {
        self.0.push(format!("reuse:{}", suite.id));
    }
    fn check_finished(&mut self, _: &[String], _: usize, _: usize, result: &CheckExecutionResult) {
        self.0.push(format!("check:{}", result.check_id));
    }
    fn suite_finished(&mut self, _: &[String], suite: &PlannedSuite, _: &SuiteResult) {
        self.0.push(format!("finish:{}", suite.id));
    }
    fn validation_finished(&mut self, _: OverallResult) {
        self.0.push("finished".into());
    }
}

#[test]
fn memoizes_suites_but_executes_shared_check_definition_per_leaf_context() {
    let temp = TempDir::new().unwrap();
    let validator_cwd = std::env::current_dir().unwrap();
    for d in ["one", "two"] {
        fs::create_dir(temp.path().join(d)).unwrap();
    }
    let log = temp.path().join("runs.log");
    let tool = temp.path().join("tool");
    common::executable(&tool,"#!/bin/sh\nif [ \"$1\" = --version ]; then echo 1.0.0; else printf '%s:%s\\n' \"$1\" \"$PWD\" >> \"$2\"; fi\n");
    let value = json!({
      "schemaVersion":3,"workspaceRoot":".","defaultSuite":"root","outputLimitBytes":4096,
      "tools":[{"id":"fixture","program":tool,"requiresTools":[],"versionArgs":["--version"],"versionParser":"firstSemver"}],
      "checks":[
       {"id":"same","label":"Same","description":"Same definition.","toolId":"fixture","args":["same",log],"requiresTools":[],"dependsOn":[],"timeoutSeconds":5},
       {"id":"shared","label":"Shared","description":"Shared suite check.","toolId":"fixture","args":["shared",log],"requiresTools":[],"dependsOn":[],"timeoutSeconds":5}],
      "suites":[
       {"id":"shared.leaf","label":"Shared","description":"Shared leaf.","workingDirectory":".","checks":["shared"]},
       {"id":"leaf.one","label":"One","description":"First leaf.","workingDirectory":"one","checks":["same"]},
       {"id":"leaf.two","label":"Two","description":"Second leaf.","workingDirectory":"two","checks":["same"]},
       {"id":"branch.one","label":"Branch one","description":"First branch.","suites":["shared.leaf","leaf.one"]},
       {"id":"branch.two","label":"Branch two","description":"Second branch.","suites":["shared.leaf","leaf.two"]},
       {"id":"root","label":"Root","description":"Root suite.","suites":["branch.one","branch.two"]}]});
    let validated = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = plan::suite(&validated, None).unwrap();
    let mut recorder = Recorder::default();
    let outcome = runner::run_with_progress(
        &validated,
        &plan,
        Arc::new(AtomicBool::new(false)),
        &mut recorder,
    );
    assert_eq!(outcome.report.checks.len(), 3);
    assert!(outcome
        .report
        .checks
        .iter()
        .all(|v| v.status == Status::Pass));
    let same = outcome
        .report
        .checks
        .iter()
        .filter(|v| v.check_id == "same")
        .collect::<Vec<_>>();
    assert_eq!(same.len(), 2);
    assert!(same
        .iter()
        .any(|v| matches!(&v.context,CheckContext::Suite{suite_id} if suite_id=="leaf.one")));
    assert_eq!(fs::read_to_string(log).unwrap().lines().count(), 3);
    let runs = fs::read_to_string(temp.path().join("runs.log")).unwrap();
    assert!(runs.contains(&format!("same:{}", temp.path().join("one").display())));
    assert!(runs.contains(&format!("same:{}", temp.path().join("two").display())));
    assert_eq!(std::env::current_dir().unwrap(), validator_cwd);
    assert_eq!(
        outcome
            .report
            .suites
            .iter()
            .filter(|v| v.id() == "shared.leaf")
            .count(),
        1
    );
    assert_eq!(
        recorder
            .0
            .iter()
            .filter(|v| *v == "start:shared.leaf")
            .count(),
        1
    );
    assert_eq!(
        recorder
            .0
            .iter()
            .filter(|v| *v == "reuse:shared.leaf")
            .count(),
        1
    );
    assert_eq!(
        recorder
            .0
            .iter()
            .filter(|v| v.starts_with("check:"))
            .count(),
        3
    );
    assert_eq!(recorder.0.last().map(String::as_str), Some("finished"));
    let report = serde_json::to_value(&outcome.report).unwrap();
    let composite = report["suites"]
        .as_array()
        .unwrap()
        .iter()
        .find(|suite| suite["id"] == "root")
        .unwrap();
    assert!(composite.get("workingDirectory").is_none());
    let leaf = report["suites"]
        .as_array()
        .unwrap()
        .iter()
        .find(|suite| suite["id"] == "leaf.one")
        .unwrap();
    assert_eq!(leaf["workingDirectory"], "one");
}

#[test]
fn direct_check_uses_workspace_root_and_structured_selection() {
    let temp = TempDir::new().unwrap();
    let marker = temp.path().join("cwd");
    let tool = temp.path().join("tool");
    common::executable(
        &tool,
        "#!/bin/sh\nif [ \"$1\" = --version ]; then echo 1.0.0; else pwd > \"$2\"; fi\n",
    );
    let mut value = common::base_config(&tool);
    value["checks"][0]["args"] = json!(["run", marker]);
    let validated = health::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = plan::check(&validated, "fixture.check").unwrap();
    let outcome = runner::run(&validated, &plan, Arc::new(AtomicBool::new(false)));
    assert!(outcome.report.suites.is_empty());
    assert_eq!(outcome.report.workspace_root, ".");
    assert!(matches!(
        outcome.report.checks[0].context,
        CheckContext::Direct
    ));
    assert_eq!(
        fs::read_to_string(marker).unwrap().trim(),
        temp.path().canonicalize().unwrap().display().to_string()
    );
}
