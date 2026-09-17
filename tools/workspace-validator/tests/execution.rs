#![cfg(unix)]
mod common;
use serde_json::json;
use std::{
    fs,
    sync::{atomic::AtomicBool, Arc},
    thread,
    time::Duration,
};
use tempfile::TempDir;
use workspace_validator::{
    config,
    contracts::report::{
        CheckContext, CheckExecutionResult, OverallResult, Status, SuiteResult, ValidationSelection,
    },
    execution::{self, progress::ProgressReporter},
    planning::{self, PlannedSuite},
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
    let validated = config::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = planning::suite(&validated, None).unwrap();
    let mut recorder = Recorder::default();
    let outcome = execution::run_with_progress(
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
    let validated = config::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = planning::check(&validated, "fixture.check").unwrap();
    let outcome = execution::run(&validated, &plan, Arc::new(AtomicBool::new(false)));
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

#[test]
fn failed_check_skips_its_dependency_and_does_not_stop_independent_work() {
    let temp = TempDir::new().unwrap();
    let log = temp.path().join("runs.log");
    let tool = temp.path().join("tool");
    common::executable(
        &tool,
        "#!/bin/sh\nif [ \"$1\" = --version ]; then echo 1.0.0; exit 0; fi\nprintf '%s\\n' \"$1\" >> \"$2\"\nif [ \"$1\" = fail ]; then exit 7; fi\n",
    );
    let value = json!({
      "schemaVersion":3,"workspaceRoot":".","defaultSuite":"all","outputLimitBytes":4096,
      "tools":[{"id":"fixture","program":tool,"requiresTools":[],"versionArgs":["--version"],"versionParser":"firstSemver"}],
      "checks":[
       {"id":"first","label":"First","description":"Fails.","toolId":"fixture","args":["fail",log],"requiresTools":[],"dependsOn":[],"timeoutSeconds":5},
       {"id":"dependent","label":"Dependent","description":"Depends on first.","toolId":"fixture","args":["dependent",log],"requiresTools":[],"dependsOn":["first"],"timeoutSeconds":5},
       {"id":"independent","label":"Independent","description":"Still runs.","toolId":"fixture","args":["independent",log],"requiresTools":[],"dependsOn":[],"timeoutSeconds":5}],
      "suites":[{"id":"all","label":"All","description":"All checks.","checks":["first","dependent","independent"]}]
    });
    let validated = config::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = planning::suite(&validated, None).unwrap();
    let outcome = execution::run(&validated, &plan, Arc::new(AtomicBool::new(false)));
    let statuses = outcome
        .report
        .checks
        .iter()
        .map(|result| (result.check_id.as_str(), result.status))
        .collect::<std::collections::BTreeMap<_, _>>();
    assert_eq!(statuses["first"], Status::Fail);
    assert_eq!(statuses["dependent"], Status::Skipped);
    assert_eq!(statuses["independent"], Status::Pass);
    assert_eq!(outcome.report.summary.result, OverallResult::Fail);
    assert_eq!(fs::read_to_string(log).unwrap(), "fail\nindependent\n");
}

#[test]
fn cancellation_interrupts_the_active_check_and_skips_remaining_work() {
    let temp = TempDir::new().unwrap();
    let tool = temp.path().join("tool");
    common::executable(
        &tool,
        "#!/bin/sh\nif [ \"$1\" = --version ]; then echo 1.0.0; exit 0; fi\nsleep 30\n",
    );
    let value = json!({
      "schemaVersion":3,"workspaceRoot":".","defaultSuite":"all","outputLimitBytes":4096,
      "tools":[{"id":"fixture","program":tool,"requiresTools":[],"versionArgs":["--version"],"versionParser":"firstSemver"}],
      "checks":[
       {"id":"active","label":"Active","description":"Is interrupted.","toolId":"fixture","args":["run"],"requiresTools":[],"dependsOn":[],"timeoutSeconds":60},
       {"id":"remaining","label":"Remaining","description":"Is skipped.","toolId":"fixture","args":["run"],"requiresTools":[],"dependsOn":[],"timeoutSeconds":60}],
      "suites":[{"id":"all","label":"All","description":"All checks.","checks":["active","remaining"]}]
    });
    let validated = config::load(
        Some(&common::write_config(temp.path(), &value)),
        temp.path(),
    )
    .unwrap();
    let plan = planning::suite(&validated, None).unwrap();
    let cancelled = Arc::new(AtomicBool::new(false));
    let signal = cancelled.clone();
    let trigger = thread::spawn(move || {
        thread::sleep(Duration::from_millis(100));
        signal.store(true, std::sync::atomic::Ordering::SeqCst);
    });
    let outcome = execution::run(&validated, &plan, cancelled);
    trigger.join().unwrap();
    assert!(outcome.interrupted);
    assert_eq!(outcome.report.checks[0].status, Status::Fail);
    assert_eq!(
        outcome.report.checks[0].reason.as_deref(),
        Some("check interrupted")
    );
    assert_eq!(outcome.report.checks[1].status, Status::Skipped);
    assert_eq!(
        outcome.report.checks[1].reason.as_deref(),
        Some("execution interrupted")
    );
}
