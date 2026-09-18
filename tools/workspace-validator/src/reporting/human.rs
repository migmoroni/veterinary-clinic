//! Deterministic framed rendering of final validation reports.

use super::{format_duration, format_selection, format_summary, frame_rule};
use crate::contracts::report::*;
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
};

const MAX_VISIBLE_TREE_DEPTH: usize = 32;

/// Renders a complete validation report as one visually bounded terminal run.
pub fn render(report: &ValidationReport) -> String {
    let mut out = String::new();
    let title = format!(
        "Workspace Validator · Result · {}",
        format_selection(&report.selection)
    );
    let _ = writeln!(out, "{}", frame_rule('╭', &title));
    let _ = writeln!(out, "│ Workspace  .");
    let _ = writeln!(out, "│ Duration   {}", format_duration(report.duration_ms));

    section(&mut out, "Prerequisites · required tools");
    for tool in &report.tools {
        let _ = writeln!(
            out,
            "│  TOOL  {:<7} {:<16} {}",
            status(tool.status),
            tool.id,
            tool.version.as_deref().unwrap_or("")
        );
        if let Some(reason) = &tool.reason {
            let _ = writeln!(out, "│          {reason}");
        }
    }

    section(&mut out, "Validation hierarchy · GROUP → SUITE → CHECK");
    match &report.selection {
        ValidationSelection::Suite { id } => render_suite_tree(&mut out, report, id),
        ValidationSelection::Check { .. } => {
            for (index, check) in report.checks.iter().enumerate() {
                let path = TreePath::default().child(index + 1 == report.checks.len());
                render_check(&mut out, check, &path);
            }
        }
    }

    if let Some(repository) = &report.repository {
        section(&mut out, "Repository gate");
        let _ = writeln!(
            out,
            "│  GATE  {:<7} {} · {}",
            status(repository.integrity.status),
            repository.integrity.label,
            format_duration(repository.integrity.duration_ms)
        );
        if let Some(reason) = &repository.integrity.reason {
            let _ = writeln!(out, "│          {reason}");
        }
        for (prefix, values) in [
            ("+", repository.introduced.as_ref()),
            ("-", repository.removed.as_ref()),
            ("~", repository.changed.as_ref()),
        ] {
            if let Some(values) = values {
                for value in values {
                    let _ = writeln!(out, "│    {prefix} {value}");
                }
            }
        }
    }

    let diagnostics = report
        .checks
        .iter()
        .filter(|check| check.status != Status::Pass)
        .collect::<Vec<_>>();
    if !diagnostics.is_empty() {
        section(&mut out, "Diagnostics");
        for check in diagnostics {
            render_diagnostic(&mut out, check);
        }
    }

    section(&mut out, "Counted outcomes");
    let summary = &report.summary;
    let repository_gates = usize::from(report.repository.is_some());
    let _ = writeln!(
        out,
        "│  Counted  {} {} · {} {}",
        report.checks.len(),
        plural(report.checks.len(), "check", "checks"),
        repository_gates,
        plural(repository_gates, "repository gate", "repository gates")
    );
    let _ = writeln!(
        out,
        "│  PASS {} · FAIL {} · BLOCKED {} · SKIPPED {}",
        summary.pass, summary.fail, summary.blocked, summary.skipped
    );
    let footer = format!(
        "Result {} · {}",
        overall_status(summary.result),
        format_duration(report.duration_ms)
    );
    let _ = write!(out, "{}", frame_rule('╰', &footer));
    out
}

fn section(out: &mut String, label: &str) {
    let _ = writeln!(out, "{}", frame_rule('├', label));
}

fn render_suite_tree(out: &mut String, report: &ValidationReport, root: &str) {
    let suites: BTreeMap<_, _> = report
        .suites
        .iter()
        .map(|suite| (suite.id(), suite))
        .collect();
    let mut checks_by_suite: BTreeMap<&str, Vec<&CheckExecutionResult>> = BTreeMap::new();
    for check in &report.checks {
        if let CheckContext::Suite { suite_id } = &check.context {
            checks_by_suite
                .entry(suite_id.as_str())
                .or_default()
                .push(check);
        }
    }

    let mut seen = BTreeSet::new();
    let mut stack = vec![Projection::Suite {
        id: root.to_string(),
        path: TreePath::default(),
    }];
    while let Some(node) = stack.pop() {
        match node {
            Projection::Check { check, path } => render_check(out, check, &path),
            Projection::Suite { id, path } => {
                let Some(suite) = suites.get(id.as_str()) else {
                    continue;
                };
                let reused = !seen.insert(id.clone());
                render_suite(out, suite, &path, reused);
                if reused {
                    continue;
                }

                match suite {
                    SuiteResult::Composite(value) => {
                        for index in (0..value.suite_ids.len()).rev() {
                            stack.push(Projection::Suite {
                                id: value.suite_ids[index].clone(),
                                path: path.child(index + 1 == value.suite_ids.len()),
                            });
                        }
                    }
                    SuiteResult::Leaf(value) => {
                        let checks = checks_by_suite
                            .get(value.id.as_str())
                            .map(Vec::as_slice)
                            .unwrap_or(&[]);
                        for index in (0..checks.len()).rev() {
                            stack.push(Projection::Check {
                                check: checks[index],
                                path: path.child(index + 1 == checks.len()),
                            });
                        }
                    }
                }
            }
        }
    }
}

fn render_suite(out: &mut String, suite: &SuiteResult, path: &TreePath, reused: bool) {
    let summary = suite.summary();
    let (kind, label, directory, duration) = match suite {
        SuiteResult::Leaf(value) => (
            "SUITE",
            value.label.as_str(),
            Some(value.working_directory.as_str()),
            value.check_duration_ms,
        ),
        SuiteResult::Composite(value) => {
            ("GROUP", value.label.as_str(), None, value.check_duration_ms)
        }
    };
    let directory = directory.map_or_else(String::new, |value| format!(" @ {value}"));
    let reused = if reused { " · reused" } else { "" };
    let _ = writeln!(
        out,
        "│  {}{kind:<5} {:<7} {}{} · {} · {}{}",
        path.prefix(),
        status(summary_status(summary.result)),
        label,
        directory,
        format_summary(summary),
        format_duration(duration),
        reused
    );
}

fn render_check(out: &mut String, check: &CheckExecutionResult, path: &TreePath) {
    let _ = writeln!(
        out,
        "│  {}CHECK {:<7} {} [{}] · {}",
        path.prefix(),
        status(check.status),
        check.label,
        check.check_id,
        format_duration(check.duration_ms)
    );
}

fn render_diagnostic(out: &mut String, check: &CheckExecutionResult) {
    let context = match &check.context {
        CheckContext::Suite { suite_id } => suite_id.as_str(),
        CheckContext::Direct => "direct",
    };
    let _ = writeln!(
        out,
        "│  CHECK {:<7} {} [{} @ {}]",
        status(check.status),
        check.label,
        check.check_id,
        context
    );
    let _ = writeln!(out, "│          Command: {}", command(&check.argv));
    if let Some(reason) = &check.reason {
        let _ = writeln!(out, "│          Reason: {reason}");
    }
    excerpt(out, "stdout", &check.stdout, check.stdout_truncated);
    excerpt(out, "stderr", &check.stderr, check.stderr_truncated);
}

fn status(value: Status) -> &'static str {
    match value {
        Status::Pass => "PASS",
        Status::Fail => "FAIL",
        Status::Blocked => "BLOCKED",
        Status::Skipped => "SKIPPED",
    }
}

fn summary_status(result: OverallResult) -> Status {
    match result {
        OverallResult::Pass => Status::Pass,
        OverallResult::Fail => Status::Fail,
        OverallResult::Blocked => Status::Blocked,
    }
}

fn overall_status(result: OverallResult) -> &'static str {
    match result {
        OverallResult::Pass => "PASS",
        OverallResult::Fail => "FAIL",
        OverallResult::Blocked => "BLOCKED",
    }
}

fn plural<'a>(count: usize, singular: &'a str, plural: &'a str) -> &'a str {
    if count == 1 {
        singular
    } else {
        plural
    }
}

fn command(argv: &[String]) -> String {
    argv.iter()
        .map(|argument| format!("{argument:?}"))
        .collect::<Vec<_>>()
        .join(" ")
}

fn excerpt(out: &mut String, name: &str, value: &str, truncated: bool) {
    if value.trim().is_empty() {
        return;
    }
    // Failure diagnostics favor the tail because compilers and test runners
    // conventionally place the actionable summary after verbose context.
    let value: String = value
        .chars()
        .rev()
        .take(4000)
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .collect();
    let marker = if truncated { " (tail, truncated)" } else { "" };
    let _ = writeln!(out, "│          {name}{marker}:");
    for line in value.trim_end().lines() {
        let _ = writeln!(out, "│            {line}");
    }
}

enum Projection<'a> {
    Suite {
        id: String,
        path: TreePath,
    },
    Check {
        check: &'a CheckExecutionResult,
        path: TreePath,
    },
}

/// Bounded visual ancestry keeps arbitrarily deep suite graphs stack safe and
/// prevents rendering work from growing quadratically with configured depth.
#[derive(Clone, Default)]
struct TreePath {
    omitted: usize,
    branches: Vec<bool>,
}

impl TreePath {
    fn child(&self, is_last: bool) -> Self {
        let mut child = self.clone();
        child.branches.push(is_last);
        if child.branches.len() > MAX_VISIBLE_TREE_DEPTH {
            child.branches.remove(0);
            child.omitted += 1;
        }
        child
    }

    fn prefix(&self) -> String {
        let Some((current, ancestors)) = self.branches.split_last() else {
            return String::new();
        };
        let mut prefix = if self.omitted == 0 {
            String::new()
        } else {
            format!("...(+{}) ", self.omitted)
        };
        for is_last in ancestors {
            prefix.push_str(if *is_last { "   " } else { "│  " });
        }
        prefix.push_str(if *current { "└─ " } else { "├─ " });
        prefix
    }
}

#[cfg(test)]
mod tests {
    use super::render;
    use crate::contracts::report::{
        CheckContext, CheckExecutionResult, CompositeKind, CompositeSuiteResult, LeafKind,
        LeafSuiteResult, Status, SuiteResult, Summary, ValidationReport, ValidationSelection,
        REPORT_SCHEMA_VERSION,
    };

    #[test]
    fn renders_a_deep_suite_chain_without_recursive_stack_growth() {
        let depth = 10_000usize;
        let summary = Summary::from_statuses([Status::Pass]);
        let mut suites = Vec::with_capacity(depth + 1);
        for index in 0..depth {
            suites.push(SuiteResult::Composite(CompositeSuiteResult {
                id: format!("n{index}"),
                label: format!("Node {index}"),
                description: "Deep composite.".into(),
                kind: CompositeKind::Composite,
                level: depth - index,
                check_duration_ms: 0,
                summary: summary.clone(),
                suite_ids: vec![if index + 1 == depth {
                    "leaf".into()
                } else {
                    format!("n{}", index + 1)
                }],
            }));
        }
        suites.push(SuiteResult::Leaf(LeafSuiteResult {
            id: "leaf".into(),
            label: "Leaf".into(),
            description: "Deep leaf.".into(),
            kind: LeafKind::Leaf,
            level: 0,
            working_directory: ".".into(),
            check_duration_ms: 0,
            summary: summary.clone(),
            check_ids: vec!["fixture".into()],
        }));
        let report = ValidationReport {
            schema_version: REPORT_SCHEMA_VERSION,
            selection: ValidationSelection::Suite { id: "n0".into() },
            workspace_root: ".".into(),
            started_at_unix_ms: 0,
            duration_ms: 0,
            tools: vec![],
            suites,
            checks: vec![],
            repository: None,
            summary,
        };
        let rendered = render(&report);
        assert!(rendered.contains("Leaf @ ."));
        assert!(rendered.contains("...(+9968)"));
        assert!(rendered.starts_with("╭─ Workspace Validator"));
        assert!(rendered.contains("\n╰─ Result PASS · 0 ms"));
    }

    #[test]
    fn nests_checks_under_their_leaf_suite() {
        let summary = Summary::from_statuses([Status::Pass]);
        let report = ValidationReport {
            schema_version: REPORT_SCHEMA_VERSION,
            selection: ValidationSelection::Suite { id: "root".into() },
            workspace_root: ".".into(),
            started_at_unix_ms: 0,
            duration_ms: 25,
            tools: vec![],
            suites: vec![SuiteResult::Leaf(LeafSuiteResult {
                id: "root".into(),
                label: "Rust".into(),
                description: "Rust checks.".into(),
                kind: LeafKind::Leaf,
                level: 0,
                working_directory: ".".into(),
                check_duration_ms: 25,
                summary: summary.clone(),
                check_ids: vec!["rust.format".into()],
            })],
            checks: vec![CheckExecutionResult {
                check_id: "rust.format".into(),
                context: CheckContext::Suite {
                    suite_id: "root".into(),
                },
                label: "Rust formatting".into(),
                description: "Checks formatting.".into(),
                argv: vec!["cargo".into(), "fmt".into()],
                status: Status::Pass,
                exit_code: Some(0),
                duration_ms: 25,
                timeout_seconds: 30,
                timed_out: false,
                stdout_truncated: false,
                stderr_truncated: false,
                stdout: String::new(),
                stderr: String::new(),
                reason: None,
            }],
            repository: None,
            summary,
        };
        let rendered = render(&report);
        assert!(rendered.contains("SUITE PASS    Rust @ . · 1 check · 25 ms"));
        assert!(rendered.contains("└─ CHECK PASS    Rust formatting [rust.format] · 25 ms"));
        assert!(rendered.contains("Counted  1 check · 0 repository gates"));
    }
}
