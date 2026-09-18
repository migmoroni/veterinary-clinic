//! Interactive presentation of active validation execution.
//!
//! This module observes typed progress events emitted by the operational
//! executor. It owns only terminal presentation state and never starts tools,
//! checks, or repository operations.

use super::format::{format_duration, format_selection, format_summary, status_label};
use super::theme::{Role, Theme};
use crate::{
    contracts::{
        config::CheckConfig,
        report::{
            CheckExecutionResult, GroupResult, OverallResult, Status, SuiteResult,
            ValidationSelection,
        },
    },
    execution::progress::{ProgressPhase, ProgressReporter},
    planning::{ExecutionNodeRef, PlannedGroup, PlannedSuite},
};
use indicatif::{MultiProgress, ProgressBar, ProgressStyle};
use std::{
    collections::BTreeMap,
    time::{Duration, Instant},
};

struct NodeLine {
    bar: ProgressBar,
    label: String,
    /// Whether each visible branch, from the root down, is its parent's last child.
    branches: Vec<bool>,
}

/// Interactive terminal presentation for hierarchical validation progress.
///
/// Bars are keyed by full membership path rather than suite ID so a reused
/// suite can advance each visible parent while execution remains memoized.
pub struct TerminalExecutionReporter {
    theme: Theme,
    multi: MultiProgress,
    nodes: BTreeMap<String, NodeLine>,
    header: Option<ProgressBar>,
    phase: Option<ProgressBar>,
    direct: Option<ProgressBar>,
    started: Option<Instant>,
}

impl TerminalExecutionReporter {
    /// Creates a reporter using one resolved theme for the complete run.
    pub fn new(theme: Theme) -> Self {
        Self {
            theme,
            multi: MultiProgress::new(),
            nodes: BTreeMap::new(),
            header: None,
            phase: None,
            direct: None,
            started: None,
        }
    }

    fn key(path: &[ExecutionNodeRef]) -> String {
        path.iter()
            .map(|node| match node {
                ExecutionNodeRef::Group { id } => format!("g:{id}"),
                ExecutionNodeRef::Suite { id } => format!("s:{id}"),
            })
            .collect::<Vec<_>>()
            .join("/")
    }

    fn spinner(&self, message: String) -> ProgressBar {
        let bar = self.multi.add(ProgressBar::new_spinner());
        bar.set_style(active_spinner_style(&self.theme));
        bar.set_prefix(self.theme.paint(Role::Border, "│ "));
        bar.set_message(message);
        bar.enable_steady_tick(Duration::from_millis(80));
        bar
    }

    /// Derives a tree position from the parent's current progress before the
    /// child advances it. Presentation therefore follows declared suite order
    /// without leaking graph traversal concerns back into execution.
    fn branches_for(&self, path: &[ExecutionNodeRef]) -> Vec<bool> {
        if path.len() <= 1 {
            return Vec::new();
        }
        let parent_key = Self::key(&path[..path.len() - 1]);
        let Some(parent) = self.nodes.get(&parent_key) else {
            return vec![false; path.len() - 1];
        };
        let mut branches = parent.branches.clone();
        let is_last = parent
            .bar
            .length()
            .is_none_or(|total| parent.bar.position() + 1 >= total);
        branches.push(is_last);
        branches
    }

    fn advance_parent(&self, path: &[ExecutionNodeRef]) {
        if path.len() <= 1 {
            return;
        }
        if let Some(parent) = self.nodes.get(&Self::key(&path[..path.len() - 1])) {
            parent.bar.inc(1);
        }
    }
}
impl Default for TerminalExecutionReporter {
    fn default() -> Self {
        Self::new(Theme::plain())
    }
}

impl ProgressReporter for TerminalExecutionReporter {
    fn validation_started(&mut self, selection: &ValidationSelection) {
        self.started = Some(Instant::now());
        let header = self.multi.add(ProgressBar::new_spinner());
        header.set_style(ProgressStyle::with_template("{wide_msg}").unwrap());
        header.set_message(self.theme.frame_rule(
            '╭',
            &format!(
                "Workspace Validator · Execution · {}",
                format_selection(selection)
            ),
            Role::Heading,
        ));
        header.finish();
        self.header = Some(header);
    }

    fn phase_started(&mut self, phase: ProgressPhase) {
        self.phase = Some(self.spinner(phase_label(phase).into()));
    }

    fn phase_finished(&mut self, phase: ProgressPhase, status: Status) {
        if let Some(bar) = self.phase.take() {
            let duration = format_duration(bar.elapsed().as_millis() as u64);
            finish_line(
                &bar,
                self.theme.paint(Role::Border, "│ "),
                status,
                format!(
                    "{}  {}",
                    phase_label(phase),
                    self.theme.paint(Role::Duration, duration)
                ),
                &self.theme,
            );
        }
    }

    fn group_started(&mut self, path: &[ExecutionNodeRef], group: &PlannedGroup, total: usize) {
        let branches = self.branches_for(path);
        let bar = self.multi.add(ProgressBar::new(total as u64));
        bar.set_style(active_suite_style(&self.theme));
        bar.set_prefix(self.theme.paint(Role::Border, tree_prefix(&branches)));
        bar.set_message(format!(
            "{} {}",
            self.theme.paint(Role::Group, "GROUP"),
            group.label
        ));
        bar.enable_steady_tick(Duration::from_millis(80));
        self.nodes.insert(
            Self::key(path),
            NodeLine {
                bar,
                label: group.label.clone(),
                branches,
            },
        );
    }

    fn group_reused(
        &mut self,
        path: &[ExecutionNodeRef],
        group: &PlannedGroup,
        result: &GroupResult,
    ) {
        let branches = self.branches_for(path);
        let bar = self.multi.add(ProgressBar::new_spinner());
        finish_line(
            &bar,
            self.theme.paint(Role::Border, tree_prefix(&branches)),
            summary_status(result.summary.result),
            format!(
                "{} {}  {} · {}",
                self.theme.paint(Role::Group, "GROUP"),
                group.label,
                self.theme.paint(Role::Shared, "reused"),
                format_summary(&result.summary)
            ),
            &self.theme,
        );
        self.advance_parent(path);
    }

    fn group_finished(
        &mut self,
        path: &[ExecutionNodeRef],
        group: &PlannedGroup,
        result: &GroupResult,
    ) {
        if let Some(line) = self.nodes.remove(&Self::key(path)) {
            finish_line(
                &line.bar,
                self.theme.paint(Role::Border, tree_prefix(&line.branches)),
                summary_status(result.summary.result),
                format!(
                    "{} {}  {} · {}",
                    self.theme.paint(Role::Group, "GROUP"),
                    group.label,
                    format_summary(&result.summary),
                    self.theme
                        .paint(Role::Duration, format_duration(result.check_duration_ms))
                ),
                &self.theme,
            );
        }
        self.advance_parent(path);
    }

    fn suite_started(&mut self, path: &[ExecutionNodeRef], suite: &PlannedSuite, total: usize) {
        let branches = self.branches_for(path);
        let bar = self.multi.add(ProgressBar::new(total as u64));
        bar.set_style(active_suite_style(&self.theme));
        bar.set_prefix(self.theme.paint(Role::Border, tree_prefix(&branches)));
        bar.set_message(format!(
            "{} {}",
            self.theme.paint(Role::Suite, "SUITE"),
            suite.label
        ));
        bar.enable_steady_tick(Duration::from_millis(80));
        self.nodes.insert(
            Self::key(path),
            NodeLine {
                bar,
                label: suite.label.clone(),
                branches,
            },
        );
    }

    fn suite_reused(
        &mut self,
        path: &[ExecutionNodeRef],
        suite: &PlannedSuite,
        result: &SuiteResult,
    ) {
        let branches = self.branches_for(path);
        let summary = &result.summary;
        let bar = self.multi.add(ProgressBar::new_spinner());
        finish_line(
            &bar,
            self.theme.paint(Role::Border, tree_prefix(&branches)),
            summary_status(summary.result),
            format!(
                "{} {}  {} · {}",
                self.theme.paint(Role::Suite, "SUITE"),
                suite.label,
                self.theme.paint(Role::Shared, "reused"),
                format_summary(summary)
            ),
            &self.theme,
        );
        // Reused suites do not create another bar, but they still complete one
        // unit of work in the parent path that referenced them.
        self.advance_parent(path);
    }

    fn check_started(
        &mut self,
        path: &[ExecutionNodeRef],
        _position: usize,
        _total: usize,
        check: &CheckConfig,
    ) {
        if let Some(line) = self.nodes.get(&Self::key(path)) {
            line.bar
                .set_message(active_check_message(&line.label, &check.label, &self.theme));
        }
    }

    fn check_finished(
        &mut self,
        path: &[ExecutionNodeRef],
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
        if let Some(line) = self.nodes.get(&Self::key(path)) {
            line.bar.inc(1);
        }
    }

    fn suite_finished(
        &mut self,
        path: &[ExecutionNodeRef],
        suite: &PlannedSuite,
        result: &SuiteResult,
    ) {
        if let Some(line) = self.nodes.remove(&Self::key(path)) {
            let summary = &result.summary;
            let duration = result.check_duration_ms;
            finish_line(
                &line.bar,
                self.theme.paint(Role::Border, tree_prefix(&line.branches)),
                summary_status(summary.result),
                format!(
                    "{} {}  {} · {}",
                    self.theme.paint(Role::Suite, "SUITE"),
                    suite.label,
                    format_summary(summary),
                    self.theme.paint(Role::Duration, format_duration(duration))
                ),
                &self.theme,
            );
        }
        // A child suite advances its parent only after its final aggregate is
        // available, keeping nested bars aligned with execution semantics.
        self.advance_parent(path);
    }

    fn direct_check_started(&mut self, position: usize, total: usize, check: &CheckConfig) {
        self.direct = Some(self.spinner(format!(
            "[{position}/{total}] {}",
            self.theme.paint(Role::Check, &check.label)
        )));
    }

    fn direct_check_finished(
        &mut self,
        _position: usize,
        _total: usize,
        result: &CheckExecutionResult,
    ) {
        if let Some(bar) = self.direct.take() {
            finish_line(
                &bar,
                self.theme.paint(Role::Border, "│ "),
                result.status,
                format!(
                    "{}  {}",
                    self.theme.paint(Role::Check, &result.label),
                    self.theme
                        .paint(Role::Duration, format_duration(result.duration_ms))
                ),
                &self.theme,
            );
        }
    }

    fn validation_finished(&mut self, result: OverallResult) {
        if let Some(bar) = self.phase.take() {
            bar.finish_and_clear();
        }
        if let Some(bar) = self.direct.take() {
            bar.finish_and_clear();
        }
        for (_, line) in std::mem::take(&mut self.nodes) {
            line.bar.finish_and_clear();
        }
        self.header = None;
        let duration = self
            .started
            .take()
            .map(|started| format_duration(started.elapsed().as_millis() as u64))
            .unwrap_or_else(|| "0 ms".into());
        let status = summary_status(result);
        let footer = self.multi.add(ProgressBar::new_spinner());
        footer.set_style(completed_frame_style());
        footer.set_message(self.theme.frame_rule(
            '╰',
            &format!("Execution {} · {duration}", status_label(status)),
            status_role(status),
        ));
        // The completed execution remains in scrollback as a concise run log.
        // The detailed report is printed immediately below by the CLI.
        footer.finish();
    }
}

fn active_spinner_style(theme: &Theme) -> ProgressStyle {
    ProgressStyle::with_template(&format!(
        "{{prefix}}{} {{wide_msg}}  {}",
        styled_placeholder("spinner", &theme.indicatif_modifier(Role::ActiveSpinner)),
        styled_placeholder("elapsed_precise", &theme.indicatif_modifier(Role::Duration))
    ))
    .unwrap()
}

fn active_suite_style(theme: &Theme) -> ProgressStyle {
    let complete = theme.indicatif_modifier(Role::ProgressComplete);
    let pending = theme.indicatif_modifier(Role::ProgressPending);
    ProgressStyle::with_template(&format!(
        "{{prefix}}{} {} {{pos:>2}}/{{len:<2}} {{wide_msg}}  {}",
        styled_placeholder("spinner", &theme.indicatif_modifier(Role::ActiveSpinner)),
        bar_placeholder(&complete, &pending),
        styled_placeholder("elapsed_precise", &theme.indicatif_modifier(Role::Duration))
    ))
    .unwrap()
    .progress_chars("━╸─")
}

fn completed_style(theme: &Theme, status: Status) -> ProgressStyle {
    ProgressStyle::with_template(&format!(
        "{{prefix}}{} {{wide_msg}}",
        styled_placeholder("spinner", &theme.indicatif_modifier(status_role(status)))
    ))
    .unwrap()
    .tick_strings(&["", status_label(status)])
}

fn styled_placeholder(field: &str, modifier: &str) -> String {
    if modifier.is_empty() {
        format!("{{{field}}}")
    } else {
        format!("{{{field}:{modifier}}}")
    }
}

fn bar_placeholder(complete: &str, pending: &str) -> String {
    if complete.is_empty() && pending.is_empty() {
        "{bar:14}".into()
    } else {
        format!("{{bar:14{}/{}}}", complete, pending.trim_start_matches('.'))
    }
}

fn completed_frame_style() -> ProgressStyle {
    ProgressStyle::with_template("{wide_msg}").unwrap()
}

fn finish_line(bar: &ProgressBar, prefix: String, status: Status, message: String, theme: &Theme) {
    bar.disable_steady_tick();
    bar.set_prefix(prefix);
    bar.set_message(message);
    bar.set_style(completed_style(theme, status));
    bar.finish();
}

fn tree_prefix(branches: &[bool]) -> String {
    let mut prefix = String::from("│ ");
    let Some((current, ancestors)) = branches.split_last() else {
        return prefix;
    };
    prefix.reserve(branches.len() * 3);
    for is_last in ancestors {
        prefix.push_str(if *is_last { "   " } else { "│  " });
    }
    prefix.push_str(if *current { "└─ " } else { "├─ " });
    prefix
}

fn active_check_message(suite_label: &str, check_label: &str, theme: &Theme) -> String {
    if suite_label.eq_ignore_ascii_case(check_label) {
        theme.paint(Role::Check, suite_label)
    } else {
        format!("{suite_label} › {}", theme.paint(Role::Check, check_label))
    }
}

fn phase_label(phase: ProgressPhase) -> &'static str {
    match phase {
        ProgressPhase::Prerequisites => "Checking required tools",
        ProgressPhase::InitialRepositorySnapshot => "Capturing initial repository state",
        ProgressPhase::FinalRepositorySnapshot => "Checking repository integrity",
    }
}

fn summary_status(result: OverallResult) -> Status {
    match result {
        OverallResult::Pass => Status::Pass,
        OverallResult::Fail => Status::Fail,
        OverallResult::Blocked => Status::Blocked,
    }
}

fn status_role(status: Status) -> Role {
    match status {
        Status::Pass => Role::Success,
        Status::Fail => Role::Failure,
        Status::Blocked => Role::Blocked,
        Status::Skipped => Role::Skipped,
    }
}

#[cfg(test)]
mod tests {
    use super::{
        active_check_message, active_spinner_style, bar_placeholder, completed_style,
        styled_placeholder, tree_prefix, TerminalExecutionReporter,
    };
    use crate::contracts::report::Status;
    use crate::reporting::theme::{Theme, ThemeProfile};
    use console::strip_ansi_codes;

    #[test]
    fn tree_prefix_preserves_open_ancestor_branches() {
        assert_eq!(tree_prefix(&[]), "│ ");
        assert_eq!(tree_prefix(&[false]), "│ ├─ ");
        assert_eq!(tree_prefix(&[true]), "│ └─ ");
        assert_eq!(tree_prefix(&[false, true]), "│ │  └─ ");
        assert_eq!(tree_prefix(&[true, false]), "│    ├─ ");
    }

    #[test]
    fn active_check_message_does_not_repeat_identical_labels() {
        let plain = Theme::plain();
        assert_eq!(
            active_check_message("Testes Rust", "Testes Rust", &plain),
            "Testes Rust"
        );
        assert_eq!(
            active_check_message("Svelte", "Análise estática Svelte", &plain),
            "Svelte › Análise estática Svelte"
        );

        let standard = Theme::for_profile(ThemeProfile::Standard);
        assert_eq!(
            strip_ansi_codes(&active_check_message(
                "Svelte",
                "Análise estática Svelte",
                &standard
            )),
            "Svelte › Análise estática Svelte"
        );
    }

    #[test]
    fn default_reporter_and_plain_templates_have_no_style_modifiers() {
        let reporter = TerminalExecutionReporter::default();
        assert_eq!(reporter.theme.profile(), ThemeProfile::Plain);
        let standard = TerminalExecutionReporter::new(Theme::for_profile(ThemeProfile::Standard));
        assert_eq!(standard.theme.profile(), ThemeProfile::Standard);
        let _ = active_spinner_style(&Theme::plain());
        assert_eq!(styled_placeholder("spinner", ""), "{spinner}");
        assert_eq!(bar_placeholder("", ""), "{bar:14}");
    }

    #[test]
    fn completed_progress_keeps_explicit_status_labels() {
        let theme = Theme::for_profile(ThemeProfile::Standard);
        for (status, label) in [
            (Status::Pass, "PASS"),
            (Status::Fail, "FAIL"),
            (Status::Blocked, "BLOCKED"),
            (Status::Skipped, "SKIPPED"),
        ] {
            assert_eq!(completed_style(&theme, status).get_final_tick_str(), label);
        }
    }
}
