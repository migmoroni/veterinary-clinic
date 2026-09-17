use super::format_duration;
use crate::{
    model::{
        CheckConfig, CheckExecutionResult, OverallResult, Status, SuiteResult, ValidationSelection,
    },
    plan::{PlannedSuite, PlannedSuiteKind},
    progress::{ProgressPhase, ProgressReporter},
};
use indicatif::{MultiProgress, ProgressBar, ProgressStyle};
use std::{collections::BTreeMap, time::Duration};

pub struct TerminalProgress {
    multi: MultiProgress,
    bars: BTreeMap<String, ProgressBar>,
    phase: Option<ProgressBar>,
    direct: Option<ProgressBar>,
}

impl TerminalProgress {
    pub fn new() -> Self {
        Self {
            multi: MultiProgress::new(),
            bars: BTreeMap::new(),
            phase: None,
            direct: None,
        }
    }
    fn key(path: &[String]) -> String {
        path.join("/")
    }
    fn spinner(&self, message: String) -> ProgressBar {
        let bar = self.multi.add(ProgressBar::new_spinner());
        bar.set_style(
            ProgressStyle::with_template("  {spinner:.cyan} {wide_msg} {elapsed_precise}").unwrap(),
        );
        bar.set_message(message);
        bar.enable_steady_tick(Duration::from_millis(80));
        bar
    }
}
impl Default for TerminalProgress {
    fn default() -> Self {
        Self::new()
    }
}

impl ProgressReporter for TerminalProgress {
    fn validation_started(&mut self, _selection: &ValidationSelection) {}
    fn phase_started(&mut self, phase: ProgressPhase) {
        self.phase = Some(self.spinner(phase_label(phase).into()));
    }
    fn phase_finished(&mut self, _phase: ProgressPhase, status: Status) {
        if let Some(bar) = self.phase.take() {
            bar.finish_with_message(status_label(status).to_string());
        }
    }
    fn suite_started(&mut self, path: &[String], suite: &PlannedSuite, total: usize) {
        let bar = self.multi.add(ProgressBar::new(total as u64));
        bar.set_style(
            ProgressStyle::with_template("{prefix:.bold} {msg} [{bar:24.cyan/blue}] {pos}/{len}")
                .unwrap()
                .progress_chars("##-"),
        );
        bar.set_prefix(format!("N{}", suite.level));
        let message = match &suite.kind {
            PlannedSuiteKind::Leaf {
                relative_working_directory,
                ..
            } => format!("{} [{}]", suite.label, relative_working_directory),
            PlannedSuiteKind::Composite { .. } => suite.label.clone(),
        };
        bar.set_message(message);
        self.bars.insert(Self::key(path), bar);
    }
    fn suite_reused(&mut self, path: &[String], _suite: &PlannedSuite, _result: &SuiteResult) {
        let mut parent = path.to_vec();
        parent.pop();
        if let Some(bar) = self.bars.get(&Self::key(&parent)) {
            bar.inc(1);
        }
    }
    fn check_started(
        &mut self,
        path: &[String],
        _position: usize,
        _total: usize,
        check: &CheckConfig,
    ) {
        if let Some(bar) = self.bars.get(&Self::key(path)) {
            bar.set_message(check.label.clone());
        }
    }
    fn check_finished(
        &mut self,
        path: &[String],
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
        if let Some(bar) = self.bars.get(&Self::key(path)) {
            bar.inc(1);
        }
    }
    fn suite_finished(&mut self, path: &[String], suite: &PlannedSuite, result: &SuiteResult) {
        if let Some(bar) = self.bars.remove(&Self::key(path)) {
            let summary = result.summary();
            bar.finish_with_message(format!(
                "{} {} | {} PASS | {} FAIL | {} BLOCKED | {} SKIPPED | {}",
                status_label(summary_status(summary.result)),
                suite.label,
                summary.pass,
                summary.fail,
                summary.blocked,
                summary.skipped,
                format_duration(match result {
                    SuiteResult::Leaf(v) => v.check_duration_ms,
                    SuiteResult::Composite(v) => v.check_duration_ms,
                })
            ));
        }
        let mut parent = path.to_vec();
        parent.pop();
        if let Some(bar) = self.bars.get(&Self::key(&parent)) {
            bar.inc(1);
        }
    }
    fn direct_check_started(&mut self, position: usize, total: usize, check: &CheckConfig) {
        self.direct = Some(self.spinner(format!("[{position}/{total}] {}", check.label)));
    }
    fn direct_check_finished(
        &mut self,
        _position: usize,
        _total: usize,
        result: &CheckExecutionResult,
    ) {
        if let Some(bar) = self.direct.take() {
            bar.finish_with_message(format!("{} {}", status_label(result.status), result.label));
        }
    }
    fn validation_finished(&mut self, _result: OverallResult) {
        if let Some(bar) = self.phase.take() {
            bar.finish_and_clear();
        }
        if let Some(bar) = self.direct.take() {
            bar.finish_and_clear();
        }
    }
}

fn phase_label(phase: ProgressPhase) -> &'static str {
    match phase {
        ProgressPhase::Prerequisites => "Checking required tools",
        ProgressPhase::InitialRepositorySnapshot => "Capturing initial repository state",
        ProgressPhase::FinalRepositorySnapshot => "Checking repository integrity",
    }
}
fn status_label(status: Status) -> &'static str {
    match status {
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
