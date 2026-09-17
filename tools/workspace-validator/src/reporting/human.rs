//! Deterministic multiline rendering of final validation reports.

use super::format_duration;
use crate::contracts::report::*;
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
};

/// Renders a complete validation report for human-oriented terminal output.
pub fn render(report: &ValidationReport) -> String {
    let mut out = String::new();
    let selection = match &report.selection {
        ValidationSelection::Suite { id } => format!("suite {id}"),
        ValidationSelection::Check { id } => format!("check {id}"),
    };
    let _ = writeln!(
        out,
        "Workspace Validator\nSelection:  {selection}\nWorkspace:  .\nDuration:   {}",
        format_duration(report.duration_ms)
    );
    let _ = writeln!(out, "\nTools");
    for tool in &report.tools {
        let _ = writeln!(
            out,
            "  {:<7} {:<16} {}",
            status(tool.status),
            tool.id,
            tool.version.as_deref().unwrap_or("")
        );
        if let Some(reason) = &tool.reason {
            let _ = writeln!(out, "          {reason}");
        }
    }
    if let ValidationSelection::Suite { id } = &report.selection {
        let _ = writeln!(out, "\nSuites");
        let map: BTreeMap<_, _> = report.suites.iter().map(|s| (s.id(), s)).collect();
        project(&mut out, id, &map, 0, &mut BTreeSet::new());
    }
    let _ = writeln!(out, "\nChecks");
    for check in &report.checks {
        let context = match &check.context {
            CheckContext::Suite { suite_id } => suite_id.as_str(),
            CheckContext::Direct => "direct",
        };
        let _ = writeln!(
            out,
            "  {:<7} {} [{} @ {}] ({})",
            status(check.status),
            check.label,
            check.check_id,
            context,
            format_duration(check.duration_ms)
        );
        if check.status != Status::Pass {
            let _ = writeln!(out, "          Command: {}", command(&check.argv));
            if let Some(reason) = &check.reason {
                let _ = writeln!(out, "          Reason: {reason}");
            }
            excerpt(&mut out, "stdout", &check.stdout, check.stdout_truncated);
            excerpt(&mut out, "stderr", &check.stderr, check.stderr_truncated);
        }
    }
    if let Some(repo) = &report.repository {
        let _ = writeln!(
            out,
            "\nRepository integrity\n  {:<7} {} ({})",
            status(repo.integrity.status),
            repo.integrity.label,
            format_duration(repo.integrity.duration_ms)
        );
        if let Some(reason) = &repo.integrity.reason {
            let _ = writeln!(out, "          {reason}");
        }
        for (prefix, values) in [
            ("+", repo.introduced.as_ref()),
            ("-", repo.removed.as_ref()),
            ("~", repo.changed.as_ref()),
        ] {
            if let Some(values) = values {
                for value in values {
                    let _ = writeln!(out, "  {prefix} {value}");
                }
            }
        }
    }
    let s = &report.summary;
    let _ = write!(
        out,
        "\nSummary\n  PASS {} | FAIL {} | BLOCKED {} | SKIPPED {}\n  Result: {:?}",
        s.pass, s.fail, s.blocked, s.skipped, s.result
    );
    out
}

fn project(
    out: &mut String,
    id: &str,
    map: &BTreeMap<&str, &SuiteResult>,
    initial_depth: usize,
    seen: &mut BTreeSet<String>,
) {
    // Iterative projection keeps untrusted suite depth stack safe. `seen`
    // mirrors execution memoization so shared suites remain visible without
    // recursively printing their descendants more than once.
    let mut stack = vec![(id.to_string(), initial_depth)];
    while let Some((id, depth)) = stack.pop() {
        let Some(result) = map.get(id.as_str()) else {
            continue;
        };
        let reused = !seen.insert(id);
        let summary = result.summary();
        let (level, label, dir, duration, children) = match result {
            SuiteResult::Leaf(v) => (
                v.level,
                &v.label,
                Some(v.working_directory.as_str()),
                v.check_duration_ms,
                None,
            ),
            SuiteResult::Composite(v) => (
                v.level,
                &v.label,
                None,
                v.check_duration_ms,
                Some(&v.suite_ids),
            ),
        };
        let directory = dir.map_or_else(String::new, |dir| format!(" [{dir}]"));
        let _ = writeln!(
            out,
            "{}{} N{} {}{} {}{}",
            tree_indent(depth),
            status(match summary.result {
                OverallResult::Pass => Status::Pass,
                OverallResult::Fail => Status::Fail,
                OverallResult::Blocked => Status::Blocked,
            }),
            level,
            label,
            directory,
            format_duration(duration),
            if reused { " (reused)" } else { "" }
        );
        if !reused {
            if let Some(children) = children {
                for child in children.iter().rev() {
                    stack.push((child.clone(), depth + 1));
                }
            }
        }
    }
}

fn tree_indent(depth: usize) -> String {
    const MAX_VISIBLE_DEPTH: usize = 32;
    if depth <= MAX_VISIBLE_DEPTH {
        "  ".repeat(depth)
    } else {
        format!(
            "{}...(+{}) ",
            "  ".repeat(MAX_VISIBLE_DEPTH),
            depth - MAX_VISIBLE_DEPTH
        )
    }
}
fn status(s: Status) -> &'static str {
    match s {
        Status::Pass => "PASS",
        Status::Fail => "FAIL",
        Status::Blocked => "BLOCKED",
        Status::Skipped => "SKIPPED",
    }
}
fn command(argv: &[String]) -> String {
    argv.iter()
        .map(|a| format!("{a:?}"))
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
    let _ = writeln!(out, "          {name}{marker}:\n{}", value.trim_end());
}

#[cfg(test)]
mod tests {
    use super::render;
    use crate::contracts::report::{
        CompositeKind, CompositeSuiteResult, LeafKind, LeafSuiteResult, Status, SuiteResult,
        Summary, ValidationReport, ValidationSelection, REPORT_SCHEMA_VERSION,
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
        assert!(rendered.contains("Leaf [.]"));
        assert!(rendered.contains("...(+9968)"));
    }
}
