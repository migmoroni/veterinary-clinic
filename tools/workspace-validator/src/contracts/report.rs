//! Version 4 validation report document types.
//!
//! Documented schema types override `schemars` metadata with empty values so
//! Rustdoc can evolve without changing the checked-in versioned JSON Schema.

use crate::contracts::config::{GroupMemberRef, RepositoryProvider};
use schemars::JsonSchema;
use serde::Serialize;
use std::collections::BTreeMap;

/// Validation report schema version emitted by this crate.
pub const REPORT_SCHEMA_VERSION: u32 = 4;

/// Outcome assigned to an individual tool, check, or integrity result.
#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "lowercase")]
pub enum Status {
    Pass,
    Fail,
    Blocked,
    Skipped,
}

/// Result of checking one declared tool during preflight.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct ToolResult {
    pub id: String,
    pub program: String,
    pub argv: Vec<String>,
    pub status: Status,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// User selection that produced a validation report.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum ValidationSelection {
    Group { id: String },
    Suite { id: String },
    Check { id: String },
}

/// Execution context that gives a check result its stable identity.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum CheckContext {
    Suite {
        #[serde(rename = "suiteId")]
        suite_id: String,
    },
    Direct,
}

/// Complete observable result of one contextual check execution.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct CheckExecutionResult {
    pub check_id: String,
    pub context: CheckContext,
    pub label: String,
    pub description: String,
    pub argv: Vec<String>,
    pub status: Status,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub exit_code: Option<i32>,
    pub duration_ms: u64,
    pub timeout_seconds: u64,
    pub timed_out: bool,
    pub stdout_truncated: bool,
    pub stderr_truncated: bool,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub stdout: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub stderr: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// Aggregated result for one executable suite.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct SuiteResult {
    pub id: String,
    pub label: String,
    pub description: String,
    pub working_directory: String,
    pub check_duration_ms: u64,
    pub summary: Summary,
    pub check_ids: Vec<String>,
}

/// Aggregated result for one ordered group composition.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct GroupResult {
    pub id: String,
    pub label: String,
    pub description: String,
    pub level: usize,
    pub check_duration_ms: u64,
    pub summary: Summary,
    pub members: Vec<GroupMemberRef>,
}

/// Synthetic result describing repository mutation detection itself.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct RepositoryIntegrityResult {
    pub id: String,
    pub label: String,
    pub status: Status,
    pub duration_ms: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// Repository snapshots and their classified differences.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct RepositoryReport {
    pub provider: RepositoryProvider,
    pub integrity: RepositoryIntegrityResult,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub before: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub after: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub introduced: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub removed: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub changed: Option<Vec<String>>,
}

/// Overall validation result derived from every counted status.
#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "lowercase")]
pub enum OverallResult {
    Pass,
    Fail,
    Blocked,
}

/// Counts of concrete statuses together with their aggregate result.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct Summary {
    pub pass: usize,
    pub fail: usize,
    pub blocked: usize,
    pub skipped: usize,
    pub result: OverallResult,
}

/// Portable version 4 document emitted after a validation run.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct ValidationReport {
    #[schemars(range(min = 4, max = 4))]
    pub schema_version: u32,
    pub selection: ValidationSelection,
    #[schemars(schema_with = "dot_schema")]
    pub workspace_root: String,
    pub started_at_unix_ms: u64,
    pub duration_ms: u64,
    pub tools: Vec<ToolResult>,
    pub groups: Vec<GroupResult>,
    pub suites: Vec<SuiteResult>,
    pub checks: Vec<CheckExecutionResult>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<RepositoryReport>,
    pub summary: Summary,
}

fn dot_schema(_: &mut schemars::SchemaGenerator) -> schemars::Schema {
    schemars::json_schema!({"const": "."})
}

impl Summary {
    /// Counts statuses and derives the strongest aggregate outcome.
    pub fn from_statuses(statuses: impl IntoIterator<Item = Status>) -> Self {
        let mut counts = BTreeMap::from([
            (Status::Pass, 0),
            (Status::Fail, 0),
            (Status::Blocked, 0),
            (Status::Skipped, 0),
        ]);
        for status in statuses {
            *counts.get_mut(&status).expect("known status") += 1;
        }
        let fail = counts[&Status::Fail];
        let blocked = counts[&Status::Blocked];
        let skipped = counts[&Status::Skipped];
        Self {
            pass: counts[&Status::Pass],
            fail,
            blocked,
            skipped,
            result: if fail > 0 {
                OverallResult::Fail
            } else if blocked > 0 || skipped > 0 {
                OverallResult::Blocked
            } else {
                OverallResult::Pass
            },
        }
    }

    /// Maps the aggregate result to the process exit code used by the CLI.
    pub fn exit_code(&self) -> i32 {
        match self.result {
            OverallResult::Pass => 0,
            OverallResult::Fail => 1,
            OverallResult::Blocked => 2,
        }
    }
}
