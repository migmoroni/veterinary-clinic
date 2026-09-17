use super::format_duration;
use crate::model::*;
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
};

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
    depth: usize,
    seen: &mut BTreeSet<String>,
) {
    let Some(result) = map.get(id) else { return };
    let reused = !seen.insert(id.into());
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
        "  ".repeat(depth),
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
            for child in children {
                project(out, child, map, depth + 1, seen);
            }
        }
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
