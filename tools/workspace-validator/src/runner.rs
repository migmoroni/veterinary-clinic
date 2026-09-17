use crate::{
    health::ValidatedConfig,
    model::*,
    plan::{PlannedSuite, PlannedSuiteKind, ValidationPlan},
    prerequisites, process,
    progress::{ProgressPhase, ProgressReporter, SilentProgress},
    repository,
};
use std::{
    collections::BTreeMap,
    sync::{
        atomic::{AtomicBool, Ordering},
        Arc,
    },
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

pub struct RunOutcome {
    pub report: ValidationReport,
    pub interrupted: bool,
}

struct RunCollections {
    check_results: BTreeMap<CheckExecutionKey, CheckExecutionResult>,
    ordered_results: Vec<CheckExecutionResult>,
    suite_results: BTreeMap<String, SuiteResult>,
}

pub fn run(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    cancelled: Arc<AtomicBool>,
) -> RunOutcome {
    run_with_progress(validated, plan, cancelled, &mut SilentProgress)
}

pub fn run_with_progress(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    cancelled: Arc<AtomicBool>,
    progress: &mut impl ProgressReporter,
) -> RunOutcome {
    let started = Instant::now();
    let started_at_unix_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64;
    progress.validation_started(&plan.selection);
    let relevant_checks = plan
        .check_executions
        .iter()
        .map(|execution| execution.check_id.clone())
        .collect::<Vec<_>>();
    progress.phase_started(ProgressPhase::Prerequisites);
    let tools = prerequisites::check_tools(validated, &relevant_checks, &cancelled);
    let prerequisite_status = if tools.iter().all(|tool| tool.status == Status::Pass) {
        Status::Pass
    } else {
        Status::Blocked
    };
    progress.phase_finished(ProgressPhase::Prerequisites, prerequisite_status);
    let tool_status: BTreeMap<_, _> = tools
        .iter()
        .map(|tool| (tool.id.clone(), tool.status))
        .collect();
    let repository_ready = validated
        .config
        .repository
        .as_ref()
        .is_some_and(|repo| tool_status.get(&repo.tool_id) == Some(&Status::Pass));
    let mut repository_duration = 0u64;
    let before = if validated.config.repository.is_some() && repository_ready {
        progress.phase_started(ProgressPhase::InitialRepositorySnapshot);
        let instant = Instant::now();
        let value = repository::snapshot(validated, &cancelled);
        repository_duration += instant.elapsed().as_millis() as u64;
        progress.phase_finished(
            ProgressPhase::InitialRepositorySnapshot,
            if value.is_ok() {
                Status::Pass
            } else {
                Status::Blocked
            },
        );
        Some(value)
    } else {
        None
    };

    let mut collections = RunCollections {
        check_results: BTreeMap::new(),
        ordered_results: Vec::new(),
        suite_results: BTreeMap::new(),
    };
    match &plan.selection {
        ValidationSelection::Check { .. } => run_direct(
            validated,
            plan,
            &tool_status,
            &cancelled,
            progress,
            &mut collections.check_results,
            &mut collections.ordered_results,
        ),
        ValidationSelection::Suite { id } => run_suites(
            validated,
            plan,
            id,
            &tool_status,
            &cancelled,
            progress,
            &mut collections,
        ),
    }

    let repository_report = validated
        .config
        .repository
        .as_ref()
        .map(|repository_config| {
            let after = if repository_ready {
                progress.phase_started(ProgressPhase::FinalRepositorySnapshot);
                let instant = Instant::now();
                let value = repository::snapshot(validated, &cancelled);
                repository_duration += instant.elapsed().as_millis() as u64;
                progress.phase_finished(
                    ProgressPhase::FinalRepositorySnapshot,
                    if value.is_ok() {
                        Status::Pass
                    } else if cancelled.load(Ordering::SeqCst) {
                        Status::Skipped
                    } else {
                        Status::Blocked
                    },
                );
                Some(value)
            } else {
                None
            };
            let (
                integrity_status,
                reason,
                before_entries,
                after_entries,
                introduced,
                removed,
                changed,
            ) = match (before.as_ref(), after.as_ref()) {
                (Some(Ok(before)), Some(Ok(after))) => {
                    let instant = Instant::now();
                    let (introduced, removed, changed) = repository::compare(before, after);
                    repository_duration += instant.elapsed().as_millis() as u64;
                    let mutated = repository_config.detect_mutations
                        && !(introduced.is_empty() && removed.is_empty() && changed.is_empty());
                    (
                        if mutated { Status::Fail } else { Status::Pass },
                        mutated.then(|| "validation changed Git-visible workspace state".into()),
                        Some(before.entries().to_vec()),
                        Some(after.entries().to_vec()),
                        Some(introduced),
                        Some(removed),
                        Some(changed),
                    )
                }
                (Some(Err(reason)), _) | (_, Some(Err(reason))) => (
                    if cancelled.load(Ordering::SeqCst) {
                        Status::Skipped
                    } else {
                        Status::Blocked
                    },
                    Some(reason.clone()),
                    before
                        .as_ref()
                        .and_then(|v| v.as_ref().ok())
                        .map(|v| v.entries().to_vec()),
                    after
                        .as_ref()
                        .and_then(|v| v.as_ref().ok())
                        .map(|v| v.entries().to_vec()),
                    None,
                    None,
                    None,
                ),
                _ => (
                    if cancelled.load(Ordering::SeqCst) {
                        Status::Skipped
                    } else {
                        Status::Blocked
                    },
                    Some("repository tool is unavailable".into()),
                    None,
                    None,
                    None,
                    None,
                    None,
                ),
            };
            RepositoryReport {
                provider: repository_config.provider.clone(),
                integrity: RepositoryIntegrityResult {
                    id: "repository.integrity".into(),
                    label: "Integridade do repositório".into(),
                    status: integrity_status,
                    duration_ms: repository_duration,
                    reason,
                },
                before: before_entries,
                after: after_entries,
                introduced,
                removed,
                changed,
            }
        });
    let mut statuses = collections
        .ordered_results
        .iter()
        .map(|result| result.status)
        .collect::<Vec<_>>();
    if let Some(repository) = &repository_report {
        statuses.push(repository.integrity.status);
    }
    let summary = Summary::from_statuses(statuses);
    let suites = plan
        .suites
        .iter()
        .filter_map(|suite| collections.suite_results.get(&suite.id).cloned())
        .collect();
    let report = ValidationReport {
        schema_version: REPORT_SCHEMA_VERSION,
        selection: plan.selection.clone(),
        workspace_root: ".".into(),
        started_at_unix_ms,
        duration_ms: started.elapsed().as_millis() as u64,
        tools,
        suites,
        checks: collections.ordered_results,
        repository: repository_report,
        summary,
    };
    progress.validation_finished(report.summary.result);
    RunOutcome {
        interrupted: cancelled.load(Ordering::SeqCst),
        report,
    }
}

fn run_direct(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    tools: &BTreeMap<String, Status>,
    cancelled: &Arc<AtomicBool>,
    progress: &mut impl ProgressReporter,
    results: &mut BTreeMap<CheckExecutionKey, CheckExecutionResult>,
    ordered: &mut Vec<CheckExecutionResult>,
) {
    let mut local = BTreeMap::new();
    let total = plan.check_executions.len();
    for (index, execution) in plan.check_executions.iter().enumerate() {
        let check = &validated.checks[&execution.check_id];
        progress.direct_check_started(index + 1, total, check);
        let result = execute_check(
            validated,
            check,
            CheckContext::Direct,
            &validated.workspace_root,
            &local,
            tools,
            cancelled,
        );
        local.insert(check.id.clone(), result.status);
        results.insert(execution.key.clone(), result.clone());
        ordered.push(result.clone());
        progress.direct_check_finished(index + 1, total, &result);
    }
}

struct Frame {
    id: String,
    path: Vec<String>,
    next: usize,
    started: bool,
}

fn run_suites(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    root: &str,
    tools: &BTreeMap<String, Status>,
    cancelled: &Arc<AtomicBool>,
    progress: &mut impl ProgressReporter,
    collections: &mut RunCollections,
) {
    let planned: BTreeMap<_, _> = plan
        .suites
        .iter()
        .map(|suite| (suite.id.clone(), suite))
        .collect();
    let mut stack = vec![Frame {
        id: root.into(),
        path: vec![root.into()],
        next: 0,
        started: false,
    }];
    while let Some(frame) = stack.last_mut() {
        let suite = planned[&frame.id];
        if !frame.started {
            if let Some(result) = collections.suite_results.get(&frame.id) {
                progress.suite_reused(&frame.path, suite, result);
                stack.pop();
                continue;
            }
            let total = match &suite.kind {
                PlannedSuiteKind::Leaf { check_ids, .. } => check_ids.len(),
                PlannedSuiteKind::Composite { suite_ids } => suite_ids.len(),
            };
            progress.suite_started(&frame.path, suite, total);
            frame.started = true;
            if let PlannedSuiteKind::Leaf {
                check_ids,
                working_directory,
                ..
            } = &suite.kind
            {
                let mut local = BTreeMap::new();
                for (index, check_id) in check_ids.iter().enumerate() {
                    let check = &validated.checks[check_id];
                    progress.check_started(&frame.path, index + 1, check_ids.len(), check);
                    let context = CheckContext::Suite {
                        suite_id: suite.id.clone(),
                    };
                    let result = execute_check(
                        validated,
                        check,
                        context,
                        working_directory,
                        &local,
                        tools,
                        cancelled,
                    );
                    local.insert(check_id.clone(), result.status);
                    let key = CheckExecutionKey::Suite {
                        suite_id: suite.id.clone(),
                        check_id: check_id.clone(),
                    };
                    collections.check_results.insert(key, result.clone());
                    collections.ordered_results.push(result.clone());
                    progress.check_finished(&frame.path, index + 1, check_ids.len(), &result);
                }
                let result = build_suite_result(suite, plan, &collections.check_results);
                progress.suite_finished(&frame.path, suite, &result);
                collections.suite_results.insert(suite.id.clone(), result);
                stack.pop();
            }
            continue;
        }
        let PlannedSuiteKind::Composite { suite_ids } = &suite.kind else {
            unreachable!("leaf suites finish when started")
        };
        if frame.next < suite_ids.len() {
            let child = suite_ids[frame.next].clone();
            frame.next += 1;
            let mut path = frame.path.clone();
            path.push(child.clone());
            if let Some(result) = collections.suite_results.get(&child) {
                progress.suite_reused(&path, planned[&child], result);
            } else {
                stack.push(Frame {
                    id: child,
                    path,
                    next: 0,
                    started: false,
                });
            }
        } else {
            let result = build_suite_result(suite, plan, &collections.check_results);
            progress.suite_finished(&frame.path, suite, &result);
            collections.suite_results.insert(suite.id.clone(), result);
            stack.pop();
        }
    }
}

fn execute_check(
    validated: &ValidatedConfig,
    check: &CheckConfig,
    context: CheckContext,
    cwd: &std::path::Path,
    local: &BTreeMap<String, Status>,
    tools: &BTreeMap<String, Status>,
    cancelled: &Arc<AtomicBool>,
) -> CheckExecutionResult {
    let argv = std::iter::once(validated.tools[&check.tool_id].program.clone())
        .chain(check.args.clone())
        .collect();
    let dependency = check
        .depends_on
        .iter()
        .find(|id| local.get(*id) != Some(&Status::Pass));
    let unavailable = std::iter::once(&check.tool_id)
        .chain(&check.requires_tools)
        .find(|id| tools.get(*id) != Some(&Status::Pass));
    if let Some(id) = dependency {
        return nonexecuted(
            check,
            context,
            argv,
            Status::Skipped,
            format!("dependency {id} did not pass"),
        );
    }
    if let Some(id) = unavailable {
        return nonexecuted(
            check,
            context,
            argv,
            Status::Blocked,
            format!("required tool {id} is unavailable"),
        );
    }
    if cancelled.load(Ordering::SeqCst) {
        return nonexecuted(
            check,
            context,
            argv,
            Status::Skipped,
            "execution interrupted".into(),
        );
    }
    let output = process::run(
        &validated.tools[&check.tool_id].program,
        &check.args,
        cwd,
        Duration::from_secs(check.timeout_seconds),
        validated.config.output_limit_bytes,
        cancelled,
    );
    let reason = output
        .start_error
        .clone()
        .or_else(|| output.timed_out.then(|| "check timed out".into()))
        .or_else(|| output.interrupted.then(|| "check interrupted".into()));
    let status = if output.exit_code == Some(0) && reason.is_none() {
        Status::Pass
    } else {
        Status::Fail
    };
    CheckExecutionResult {
        check_id: check.id.clone(),
        context,
        label: check.label.clone(),
        description: check.description.clone(),
        argv,
        status,
        exit_code: output.exit_code,
        duration_ms: output.duration_ms,
        timeout_seconds: check.timeout_seconds,
        timed_out: output.timed_out,
        stdout_truncated: output.stdout_truncated,
        stderr_truncated: output.stderr_truncated,
        stdout: output.stdout,
        stderr: output.stderr,
        reason,
    }
}

fn nonexecuted(
    check: &CheckConfig,
    context: CheckContext,
    argv: Vec<String>,
    status: Status,
    reason: String,
) -> CheckExecutionResult {
    CheckExecutionResult {
        check_id: check.id.clone(),
        context,
        label: check.label.clone(),
        description: check.description.clone(),
        argv,
        status,
        exit_code: None,
        duration_ms: 0,
        timeout_seconds: check.timeout_seconds,
        timed_out: false,
        stdout_truncated: false,
        stderr_truncated: false,
        stdout: String::new(),
        stderr: String::new(),
        reason: Some(reason),
    }
}

fn build_suite_result(
    suite: &PlannedSuite,
    plan: &ValidationPlan,
    results: &BTreeMap<CheckExecutionKey, CheckExecutionResult>,
) -> SuiteResult {
    let keys = &plan.descendant_check_executions[&suite.id];
    let concrete = keys
        .iter()
        .filter_map(|key| results.get(key))
        .collect::<Vec<_>>();
    let summary = Summary::from_statuses(concrete.iter().map(|result| result.status));
    let duration = concrete.iter().map(|result| result.duration_ms).sum();
    match &suite.kind {
        PlannedSuiteKind::Leaf {
            check_ids,
            relative_working_directory,
            ..
        } => SuiteResult::Leaf(LeafSuiteResult {
            id: suite.id.clone(),
            label: suite.label.clone(),
            description: suite.description.clone(),
            kind: LeafKind::Leaf,
            level: suite.level,
            working_directory: relative_working_directory.clone(),
            check_duration_ms: duration,
            summary,
            check_ids: check_ids.clone(),
        }),
        PlannedSuiteKind::Composite { suite_ids } => SuiteResult::Composite(CompositeSuiteResult {
            id: suite.id.clone(),
            label: suite.label.clone(),
            description: suite.description.clone(),
            kind: CompositeKind::Composite,
            level: suite.level,
            check_duration_ms: duration,
            summary,
            suite_ids: suite_ids.clone(),
        }),
    }
}
