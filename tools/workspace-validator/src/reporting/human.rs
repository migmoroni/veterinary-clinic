//! Final multiline report rendering for interactive output.

use super::{format_duration, format_selection, format_summary, frame_rule};
use crate::contracts::{
    config::GroupMemberRef,
    report::{CheckContext, CheckExecutionResult, Status, ValidationReport, ValidationSelection},
};
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
};

/// Renders groups, suites, checks, tools, and the repository gate distinctly.
pub fn render(report: &ValidationReport) -> String {
    let mut output = String::new();
    let _ = writeln!(output, "{}", frame_rule('╭', "Workspace Validator"));
    let _ = writeln!(
        output,
        "│ Selection: {}\n│ Result: {:?}\n│ Duration: {}",
        format_selection(&report.selection),
        report.summary.result,
        format_duration(report.duration_ms)
    );
    let _ = writeln!(output, "{}", frame_rule('├', "Tools"));
    for tool in &report.tools {
        let _ = writeln!(
            output,
            "│ TOOL  {}  {}{}",
            status_word(tool.status),
            tool.id,
            tool.version
                .as_deref()
                .map_or_else(String::new, |version| format!(" ({version})"))
        );
        if let Some(reason) = &tool.reason {
            let _ = writeln!(output, "│       {reason}");
        }
    }
    let _ = writeln!(output, "{}", frame_rule('├', "Execution tree"));
    render_tree(report, &mut output);
    let _ = writeln!(output, "{}", frame_rule('├', "Counted outcomes"));
    for check in &report.checks {
        let _ = writeln!(
            output,
            "│ CHECK {}  {}  {}",
            status_word(check.status),
            check.check_id,
            format_duration(check.duration_ms)
        );
        render_failure(check, &mut output);
    }
    if let Some(repository) = &report.repository {
        let gate = &repository.integrity;
        let _ = writeln!(
            output,
            "│ GATE  {}  {}  {}",
            status_word(gate.status),
            gate.id,
            format_duration(gate.duration_ms)
        );
        if let Some(reason) = &gate.reason {
            let _ = writeln!(output, "│       {reason}");
        }
    }
    let gate_count = usize::from(report.repository.is_some());
    let _ = writeln!(
        output,
        "│ Counted: {} checks + {} repository gate",
        report.checks.len(),
        gate_count
    );
    let _ = writeln!(output, "│ Summary: {}", format_summary(&report.summary));
    let _ = writeln!(output, "{}", frame_rule('╰', "Validation complete"));
    output
}

fn render_tree(report: &ValidationReport, output: &mut String) {
    match &report.selection {
        ValidationSelection::Check { id } => {
            if let Some(check) = report.checks.iter().find(|check| check.check_id == *id) {
                render_check_line(check, 0, output);
            }
        }
        ValidationSelection::Suite { id } => render_suite(report, id, 0, output),
        ValidationSelection::Group { id } => render_group_tree(report, id, output),
    }
}

fn render_group_tree(report: &ValidationReport, root: &str, output: &mut String) {
    enum Node {
        Group(String, usize),
        Suite(String, usize),
    }
    let groups: BTreeMap<_, _> = report
        .groups
        .iter()
        .map(|group| (group.id.as_str(), group))
        .collect();
    let mut seen_groups = BTreeSet::new();
    let mut seen_suites = BTreeSet::new();
    let mut stack = vec![Node::Group(root.into(), 0)];
    while let Some(node) = stack.pop() {
        match node {
            Node::Group(id, depth) => {
                let group = groups[&id.as_str()];
                let reused = !seen_groups.insert(id.clone());
                let _ = writeln!(
                    output,
                    "│ {}GROUP {}  {}  {}{}",
                    indent(depth),
                    status_word_from_summary(&group.summary),
                    id,
                    format_duration(group.check_duration_ms),
                    if reused { "  (shared)" } else { "" }
                );
                if !reused {
                    for member in group.members.iter().rev() {
                        match member {
                            GroupMemberRef::Group { id } => {
                                stack.push(Node::Group(id.clone(), depth + 1))
                            }
                            GroupMemberRef::Suite { id } => {
                                stack.push(Node::Suite(id.clone(), depth + 1))
                            }
                        }
                    }
                }
            }
            Node::Suite(id, depth) => {
                let reused = !seen_suites.insert(id.clone());
                render_suite_header(report, &id, depth, reused, output);
                if !reused {
                    render_suite_checks(report, &id, depth + 1, output);
                }
            }
        }
    }
}

fn render_suite(report: &ValidationReport, id: &str, depth: usize, output: &mut String) {
    render_suite_header(report, id, depth, false, output);
    render_suite_checks(report, id, depth + 1, output);
}

fn render_suite_header(
    report: &ValidationReport,
    id: &str,
    depth: usize,
    reused: bool,
    output: &mut String,
) {
    let suite = report
        .suites
        .iter()
        .find(|suite| suite.id == id)
        .expect("reported suite");
    let _ = writeln!(
        output,
        "│ {}SUITE {}  {}  {}  [{}]{}",
        indent(depth),
        status_word_from_summary(&suite.summary),
        suite.id,
        format_duration(suite.check_duration_ms),
        suite.working_directory,
        if reused { "  (shared)" } else { "" }
    );
}

fn render_suite_checks(
    report: &ValidationReport,
    suite_id: &str,
    depth: usize,
    output: &mut String,
) {
    for check in report.checks.iter().filter(
        |check| matches!(&check.context, CheckContext::Suite { suite_id: id } if id == suite_id),
    ) {
        render_check_line(check, depth, output);
    }
}

fn render_check_line(check: &CheckExecutionResult, depth: usize, output: &mut String) {
    let _ = writeln!(
        output,
        "│ {}CHECK {}  {}  {}",
        indent(depth),
        status_word(check.status),
        check.check_id,
        format_duration(check.duration_ms)
    );
}

fn render_failure(check: &CheckExecutionResult, output: &mut String) {
    if check.status == Status::Pass {
        return;
    }
    if let Some(reason) = &check.reason {
        let _ = writeln!(output, "│       Reason: {reason}");
    }
    if !check.stderr.is_empty() {
        let _ = writeln!(output, "│       stderr: {}", check.stderr.trim_end());
    }
    if !check.stdout.is_empty() {
        let _ = writeln!(output, "│       stdout: {}", check.stdout.trim_end());
    }
}

fn status_word(status: Status) -> &'static str {
    match status {
        Status::Pass => "PASS",
        Status::Fail => "FAIL",
        Status::Blocked => "BLOCKED",
        Status::Skipped => "SKIPPED",
    }
}

fn status_word_from_summary(summary: &crate::contracts::report::Summary) -> &'static str {
    if summary.fail > 0 {
        "FAIL"
    } else if summary.blocked > 0 || summary.skipped > 0 {
        "BLOCKED"
    } else {
        "PASS"
    }
}

fn indent(depth: usize) -> String {
    const MAX_VISIBLE_DEPTH: usize = 24;
    if depth <= MAX_VISIBLE_DEPTH {
        "  ".repeat(depth)
    } else {
        format!("{}… ", "  ".repeat(MAX_VISIBLE_DEPTH))
    }
}
