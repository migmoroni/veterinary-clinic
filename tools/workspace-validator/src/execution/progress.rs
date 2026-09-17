//! Progress events emitted by execution independently of presentation.

use crate::{
    contracts::{
        config::CheckConfig,
        report::{CheckExecutionResult, OverallResult, Status, SuiteResult, ValidationSelection},
    },
    planning::PlannedSuite,
};

/// Coarse execution phases outside suite and check traversal.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ProgressPhase {
    /// Version and availability checks for the required tool closure.
    Prerequisites,
    /// Repository state captured immediately before selected checks run.
    InitialRepositorySnapshot,
    /// Repository state captured after checks for mutation comparison.
    FinalRepositorySnapshot,
}

/// Receives validation lifecycle events without controlling execution.
///
/// Every method has a no-op default so consumers can implement only the event
/// granularity their presentation needs. Implementations must remain
/// observational: mutating the plan or initiating validation work here would
/// couple presentation back into execution.
pub trait ProgressReporter {
    /// Signals the beginning of a selected validation run.
    fn validation_started(&mut self, _selection: &ValidationSelection) {}
    /// Signals the beginning of a coarse orchestration phase.
    fn phase_started(&mut self, _phase: ProgressPhase) {}
    /// Signals completion of a coarse orchestration phase.
    fn phase_finished(&mut self, _phase: ProgressPhase, _status: Status) {}
    /// Signals first entry into a suite path.
    fn suite_started(&mut self, _path: &[String], _suite: &PlannedSuite, _immediate_total: usize) {}
    /// Signals that a shared suite reuses an already computed result.
    fn suite_reused(&mut self, _path: &[String], _suite: &PlannedSuite, _result: &SuiteResult) {}
    /// Signals that a contextual leaf check is about to execute.
    fn check_started(
        &mut self,
        _path: &[String],
        _position: usize,
        _total: usize,
        _check: &CheckConfig,
    ) {
    }
    /// Signals completion or non-execution of a contextual leaf check.
    fn check_finished(
        &mut self,
        _path: &[String],
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
    }
    /// Signals completion of a leaf or composite suite result.
    fn suite_finished(&mut self, _path: &[String], _suite: &PlannedSuite, _result: &SuiteResult) {}
    /// Signals that a workspace-root direct check is about to execute.
    fn direct_check_started(&mut self, _position: usize, _total: usize, _check: &CheckConfig) {}
    /// Signals completion or non-execution of a direct check.
    fn direct_check_finished(
        &mut self,
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
    }
    /// Signals the final aggregate result after all report data is assembled.
    fn validation_finished(&mut self, _result: OverallResult) {}
}

/// Progress reporter that intentionally discards every event.
#[derive(Default)]
pub struct SilentProgress;
impl ProgressReporter for SilentProgress {}
