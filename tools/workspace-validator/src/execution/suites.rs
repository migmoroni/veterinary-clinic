//! Iterative suite traversal, memoization, and result aggregation.

use super::{checks, progress::ProgressReporter, RunCollections};
use crate::{
    config::ValidatedConfig,
    contracts::report::*,
    planning::{CheckExecutionKey, PlannedSuite, PlannedSuiteKind, ValidationPlan},
};
use std::{
    collections::BTreeMap,
    sync::{atomic::AtomicBool, Arc},
};

struct Frame {
    id: String,
    path: Vec<String>,
    next: usize,
    started: bool,
}

/// Traverses and executes the selected suite DAG without recursion.
pub(super) fn run(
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
    // Explicit frames preserve enter/child/exit events for arbitrarily deep
    // suite DAGs without depending on the process call stack.
    let mut stack = vec![Frame {
        id: root.into(),
        path: vec![root.into()],
        next: 0,
        started: false,
    }];
    while let Some(frame) = stack.last_mut() {
        let suite = planned[&frame.id];
        if !frame.started {
            // Memoization is keyed by suite ID: shared leaves execute once and
            // later membership paths only receive a reuse event.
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
                // Check dependencies are intentionally scoped to this leaf's
                // ordered execution context.
                let mut local = BTreeMap::new();
                for (index, check_id) in check_ids.iter().enumerate() {
                    let check = &validated.checks[check_id];
                    progress.check_started(&frame.path, index + 1, check_ids.len(), check);
                    let context = CheckContext::Suite {
                        suite_id: suite.id.clone(),
                    };
                    let result = checks::execute(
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
                let result = build_result(suite, plan, &collections.check_results);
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
            let result = build_result(suite, plan, &collections.check_results);
            progress.suite_finished(&frame.path, suite, &result);
            collections.suite_results.insert(suite.id.clone(), result);
            stack.pop();
        }
    }
}

fn build_result(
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
