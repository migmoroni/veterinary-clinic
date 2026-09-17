use crate::{
    model::{
        CheckConfig, CheckExecutionResult, OverallResult, Status, SuiteResult, ValidationSelection,
    },
    plan::PlannedSuite,
};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ProgressPhase {
    Prerequisites,
    InitialRepositorySnapshot,
    FinalRepositorySnapshot,
}

pub trait ProgressReporter {
    fn validation_started(&mut self, _selection: &ValidationSelection) {}
    fn phase_started(&mut self, _phase: ProgressPhase) {}
    fn phase_finished(&mut self, _phase: ProgressPhase, _status: Status) {}
    fn suite_started(&mut self, _path: &[String], _suite: &PlannedSuite, _immediate_total: usize) {}
    fn suite_reused(&mut self, _path: &[String], _suite: &PlannedSuite, _result: &SuiteResult) {}
    fn check_started(
        &mut self,
        _path: &[String],
        _position: usize,
        _total: usize,
        _check: &CheckConfig,
    ) {
    }
    fn check_finished(
        &mut self,
        _path: &[String],
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
    }
    fn suite_finished(&mut self, _path: &[String], _suite: &PlannedSuite, _result: &SuiteResult) {}
    fn direct_check_started(&mut self, _position: usize, _total: usize, _check: &CheckConfig) {}
    fn direct_check_finished(
        &mut self,
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
    }
    fn validation_finished(&mut self, _result: OverallResult) {}
}

#[derive(Default)]
pub struct SilentProgress;
impl ProgressReporter for SilentProgress {}
