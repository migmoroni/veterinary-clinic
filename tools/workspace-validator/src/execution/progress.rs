//! Progress events emitted by execution independently of presentation.

use crate::{
    contracts::{
        config::CheckConfig,
        report::{
            CheckExecutionResult, GroupResult, OverallResult, Status, SuiteResult,
            ValidationSelection,
        },
    },
    planning::{ExecutionNodeRef, PlannedGroup, PlannedSuite},
};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[allow(missing_docs)]
pub enum ProgressPhase {
    Prerequisites,
    InitialRepositorySnapshot,
    FinalRepositorySnapshot,
}

/// Receives typed validation lifecycle events without controlling execution.
#[allow(missing_docs)]
pub trait ProgressReporter {
    fn validation_started(&mut self, _selection: &ValidationSelection) {}
    fn phase_started(&mut self, _phase: ProgressPhase) {}
    fn phase_finished(&mut self, _phase: ProgressPhase, _status: Status) {}
    fn group_started(
        &mut self,
        _path: &[ExecutionNodeRef],
        _group: &PlannedGroup,
        _immediate_total: usize,
    ) {
    }
    fn group_reused(
        &mut self,
        _path: &[ExecutionNodeRef],
        _group: &PlannedGroup,
        _result: &GroupResult,
    ) {
    }
    fn group_finished(
        &mut self,
        _path: &[ExecutionNodeRef],
        _group: &PlannedGroup,
        _result: &GroupResult,
    ) {
    }
    fn suite_started(
        &mut self,
        _path: &[ExecutionNodeRef],
        _suite: &PlannedSuite,
        _check_total: usize,
    ) {
    }
    fn suite_reused(
        &mut self,
        _path: &[ExecutionNodeRef],
        _suite: &PlannedSuite,
        _result: &SuiteResult,
    ) {
    }
    fn suite_finished(
        &mut self,
        _path: &[ExecutionNodeRef],
        _suite: &PlannedSuite,
        _result: &SuiteResult,
    ) {
    }
    fn check_started(
        &mut self,
        _path: &[ExecutionNodeRef],
        _position: usize,
        _total: usize,
        _check: &CheckConfig,
    ) {
    }
    fn check_finished(
        &mut self,
        _path: &[ExecutionNodeRef],
        _position: usize,
        _total: usize,
        _result: &CheckExecutionResult,
    ) {
    }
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
#[allow(missing_docs)]
pub struct SilentProgress;
impl ProgressReporter for SilentProgress {}
