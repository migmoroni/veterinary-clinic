//! Human rendering of immutable completed validation reports.

use crate::contracts::{
    config::GroupMemberRef,
    report::{CheckContext, CheckExecutionResult, Status, ValidationReport, ValidationSelection},
};
use crate::reporting::format::{format_duration, format_selection, format_summary, status_label};
use crate::reporting::theme::{Role, Theme};
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
};

/// Renders a completed report with semantic styles from the selected theme.
pub fn render(report: &ValidationReport, theme: &Theme) -> String {
    let mut output = String::new();
    let border = vertical_border(theme);
    let _ = writeln!(
        output,
        "{}",
        theme.frame_rule('╭', "Workspace Validator · Result", Role::Heading)
    );
    let _ = writeln!(
        output,
        "{border} {} {}\n{border} {} {:?}\n{border} {} {}",
        theme.paint(Role::Metadata, "Selection:"),
        format_selection(&report.selection),
        theme.paint(Role::Metadata, "Result:"),
        report.summary.result,
        theme.paint(Role::Metadata, "Duration:"),
        theme.paint(Role::Duration, format_duration(report.duration_ms))
    );
    let _ = writeln!(output, "{}", theme.frame_rule('├', "Tools", Role::Section));
    for tool in &report.tools {
        let _ = writeln!(
            output,
            "{border} {}  {}  {}{}",
            theme.paint(Role::Tool, "TOOL"),
            painted_status(theme, tool.status),
            tool.id,
            tool.version
                .as_deref()
                .map_or_else(String::new, |version| format!(" ({version})"))
        );
        if let Some(reason) = &tool.reason {
            let _ = writeln!(
                output,
                "{border}       {}",
                theme.paint(Role::DiagnosticContent, reason)
            );
        }
    }
    let _ = writeln!(
        output,
        "{}",
        theme.frame_rule('├', "Execution tree", Role::Section)
    );
    render_tree(report, theme, &mut output);
    let _ = writeln!(
        output,
        "{}",
        theme.frame_rule('├', "Counted outcomes", Role::Section)
    );
    for check in &report.checks {
        let _ = writeln!(
            output,
            "{border} {} {}  {}  {}",
            theme.paint(Role::Check, "CHECK"),
            painted_status(theme, check.status),
            check.check_id,
            theme.paint(Role::Duration, format_duration(check.duration_ms))
        );
        render_failure(check, theme, &mut output);
    }
    if let Some(repository) = &report.repository {
        let gate = &repository.integrity;
        let _ = writeln!(
            output,
            "{border} {}  {}  {}  {}",
            theme.paint(Role::Gate, "GATE"),
            painted_status(theme, gate.status),
            gate.id,
            theme.paint(Role::Duration, format_duration(gate.duration_ms))
        );
        if let Some(reason) = &gate.reason {
            let _ = writeln!(
                output,
                "{border}       {}",
                theme.paint(Role::DiagnosticContent, reason)
            );
        }
    }
    let gate_count = usize::from(report.repository.is_some());
    let _ = writeln!(
        output,
        "{border} Counted: {} checks + {} repository gate",
        report.checks.len(),
        gate_count
    );
    let _ = writeln!(
        output,
        "{border} {} {}",
        theme.paint(Role::Metadata, "Summary:"),
        format_summary(&report.summary)
    );
    let _ = writeln!(
        output,
        "{}",
        theme.frame_rule('╰', "Validation complete", Role::Border)
    );
    output
}

fn render_tree(report: &ValidationReport, theme: &Theme, output: &mut String) {
    match &report.selection {
        ValidationSelection::Check { id } => {
            if let Some(check) = report.checks.iter().find(|check| check.check_id == *id) {
                render_check_line(check, 0, theme, output);
            }
        }
        ValidationSelection::Suite { id } => render_suite(report, id, 0, theme, output),
        ValidationSelection::Group { id } => render_group_tree(report, id, theme, output),
    }
}

fn render_group_tree(report: &ValidationReport, root: &str, theme: &Theme, output: &mut String) {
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
                    "{} {}{} {}  {}  {}{}",
                    vertical_border(theme),
                    indent(depth),
                    theme.paint(Role::Group, "GROUP"),
                    painted_status(theme, status_from_summary(&group.summary)),
                    id,
                    theme.paint(Role::Duration, format_duration(group.check_duration_ms)),
                    if reused {
                        format!("  {}", theme.paint(Role::Shared, "(shared)"))
                    } else {
                        String::new()
                    }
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
                render_suite_header(report, &id, depth, reused, theme, output);
                if !reused {
                    render_suite_checks(report, &id, depth + 1, theme, output);
                }
            }
        }
    }
}

fn render_suite(
    report: &ValidationReport,
    id: &str,
    depth: usize,
    theme: &Theme,
    output: &mut String,
) {
    render_suite_header(report, id, depth, false, theme, output);
    render_suite_checks(report, id, depth + 1, theme, output);
}

fn render_suite_header(
    report: &ValidationReport,
    id: &str,
    depth: usize,
    reused: bool,
    theme: &Theme,
    output: &mut String,
) {
    let suite = report
        .suites
        .iter()
        .find(|suite| suite.id == id)
        .expect("reported suite");
    let _ = writeln!(
        output,
        "{} {}{} {}  {}  {}  [{}]{}",
        vertical_border(theme),
        indent(depth),
        theme.paint(Role::Suite, "SUITE"),
        painted_status(theme, status_from_summary(&suite.summary)),
        suite.id,
        theme.paint(Role::Duration, format_duration(suite.check_duration_ms)),
        theme.paint(Role::Path, &suite.working_directory),
        if reused {
            format!("  {}", theme.paint(Role::Shared, "(shared)"))
        } else {
            String::new()
        }
    );
}

fn render_suite_checks(
    report: &ValidationReport,
    suite_id: &str,
    depth: usize,
    theme: &Theme,
    output: &mut String,
) {
    for check in report.checks.iter().filter(
        |check| matches!(&check.context, CheckContext::Suite { suite_id: id } if id == suite_id),
    ) {
        render_check_line(check, depth, theme, output);
    }
}

fn render_check_line(
    check: &CheckExecutionResult,
    depth: usize,
    theme: &Theme,
    output: &mut String,
) {
    let _ = writeln!(
        output,
        "{} {}{} {}  {}  {}",
        vertical_border(theme),
        indent(depth),
        theme.paint(Role::Check, "CHECK"),
        painted_status(theme, check.status),
        check.check_id,
        theme.paint(Role::Duration, format_duration(check.duration_ms))
    );
}

fn render_failure(check: &CheckExecutionResult, theme: &Theme, output: &mut String) {
    if check.status == Status::Pass {
        return;
    }
    if let Some(reason) = &check.reason {
        let _ = writeln!(
            output,
            "{}       {} {}",
            vertical_border(theme),
            theme.paint(Role::DiagnosticLabel, "Reason:"),
            theme.paint(Role::DiagnosticContent, reason)
        );
    }
    if !check.stderr.is_empty() {
        let _ = writeln!(
            output,
            "{}       {} {}",
            vertical_border(theme),
            theme.paint(Role::DiagnosticLabel, "stderr:"),
            theme.paint(Role::DiagnosticContent, check.stderr.trim_end())
        );
    }
    if !check.stdout.is_empty() {
        let _ = writeln!(
            output,
            "{}       {} {}",
            vertical_border(theme),
            theme.paint(Role::DiagnosticLabel, "stdout:"),
            theme.paint(Role::DiagnosticContent, check.stdout.trim_end())
        );
    }
}

fn status_from_summary(summary: &crate::contracts::report::Summary) -> Status {
    if summary.fail > 0 {
        Status::Fail
    } else if summary.blocked > 0 || summary.skipped > 0 {
        Status::Blocked
    } else {
        Status::Pass
    }
}

fn painted_status(theme: &Theme, status: Status) -> String {
    let role = match status {
        Status::Pass => Role::Success,
        Status::Fail => Role::Failure,
        Status::Blocked => Role::Blocked,
        Status::Skipped => Role::Skipped,
    };
    theme.paint(role, status_label(status))
}

fn vertical_border(theme: &Theme) -> String {
    theme.paint(Role::Border, "│")
}

fn indent(depth: usize) -> String {
    const MAX_VISIBLE_DEPTH: usize = 24;
    if depth <= MAX_VISIBLE_DEPTH {
        "  ".repeat(depth)
    } else {
        format!("{}… ", "  ".repeat(MAX_VISIBLE_DEPTH))
    }
}

#[cfg(test)]
mod tests {
    use super::{indent, render};
    use crate::contracts::{
        config::GroupMemberRef,
        report::{
            CheckContext, CheckExecutionResult, GroupResult, Status, SuiteResult, Summary,
            ValidationReport, ValidationSelection, REPORT_SCHEMA_VERSION,
        },
    };
    use crate::reporting::theme::{Theme, ThemeProfile};
    use console::{measure_text_width, strip_ansi_codes};

    #[test]
    fn completed_tree_marks_shared_suites_and_counts_only_checks() {
        let passing = Summary::from_statuses([Status::Pass]);
        let group = |id: &str, members| GroupResult {
            id: id.into(),
            label: id.into(),
            description: format!("{id} group"),
            level: usize::from(id == "root") + 1,
            check_duration_ms: 25,
            summary: passing.clone(),
            members,
        };
        let report = ValidationReport {
            schema_version: REPORT_SCHEMA_VERSION,
            selection: ValidationSelection::Group { id: "root".into() },
            workspace_root: ".".into(),
            started_at_unix_ms: 1,
            duration_ms: 25,
            tools: Vec::new(),
            groups: vec![
                group(
                    "root",
                    vec![
                        GroupMemberRef::Group { id: "left".into() },
                        GroupMemberRef::Group { id: "right".into() },
                    ],
                ),
                group(
                    "left",
                    vec![GroupMemberRef::Suite {
                        id: "shared".into(),
                    }],
                ),
                group(
                    "right",
                    vec![GroupMemberRef::Suite {
                        id: "shared".into(),
                    }],
                ),
            ],
            suites: vec![SuiteResult {
                id: "shared".into(),
                label: "Shared".into(),
                description: "Shared suite".into(),
                working_directory: ".".into(),
                check_duration_ms: 25,
                summary: passing.clone(),
                check_ids: vec!["shared.check".into()],
            }],
            checks: vec![CheckExecutionResult {
                check_id: "shared.check".into(),
                context: CheckContext::Suite {
                    suite_id: "shared".into(),
                },
                label: "Shared check".into(),
                description: "Shared check".into(),
                argv: vec!["tool".into()],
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
            summary: passing,
        };

        let rendered = render(&report, &Theme::plain());
        assert!(rendered.starts_with("╭─ Workspace Validator · Result"));
        assert_eq!(rendered.matches("SUITE PASS  shared").count(), 2);
        assert_eq!(rendered.matches("(shared)").count(), 1);
        assert!(rendered.contains("Counted: 1 checks + 0 repository gate"));
        assert!(rendered.contains("╰─ Validation complete"));

        let styled = render(&report, &Theme::for_profile(ThemeProfile::Standard));
        assert!(styled.contains('\u{1b}'));
        assert_eq!(strip_ansi_codes(&styled), rendered);
        assert_eq!(
            measure_text_width(styled.lines().next().unwrap()),
            rendered.lines().next().unwrap().chars().count()
        );
        for token in ["GROUP", "SUITE", "CHECK", "PASS", "(shared)"] {
            assert!(strip_ansi_codes(&styled).contains(token));
        }

        let mut failed = report.clone();
        failed.checks[0].status = Status::Fail;
        failed.checks[0].reason = Some("command failed".into());
        failed.checks[0].stderr = "diagnostic stderr".into();
        failed.checks[0].stdout = "diagnostic stdout".into();
        for profile in [
            ThemeProfile::Plain,
            ThemeProfile::Standard,
            ThemeProfile::HighContrast,
            ThemeProfile::Protanopia,
            ThemeProfile::Deuteranopia,
            ThemeProfile::Tritanopia,
            ThemeProfile::Achromatopsia,
            ThemeProfile::LowVision,
        ] {
            let rendered = render(&failed, &Theme::for_profile(profile));
            let stripped = strip_ansi_codes(&rendered);
            for diagnostic in [
                "FAIL",
                "Reason: command failed",
                "stderr: diagnostic stderr",
                "stdout: diagnostic stdout",
            ] {
                assert!(stripped.contains(diagnostic), "{profile:?}: {stripped}");
            }
        }
    }

    #[test]
    fn result_tree_indentation_has_a_visible_depth_limit() {
        assert_eq!(indent(2), "    ");
        assert_eq!(indent(24), "  ".repeat(24));
        assert_eq!(indent(25), format!("{}… ", "  ".repeat(24)));
    }
}
