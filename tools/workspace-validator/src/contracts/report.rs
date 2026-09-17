//! Version 3 validation report document types.
//!
//! Documented schema types override `schemars` metadata with empty values so
//! Rustdoc can evolve without changing the checked-in versioned JSON Schema.

use crate::contracts::config::RepositoryProvider;
use schemars::JsonSchema;
use serde::Serialize;
use std::collections::BTreeMap;

/// Validation report schema version emitted by this crate.
pub const REPORT_SCHEMA_VERSION: u32 = 3;

/// Outcome assigned to an individual tool, check, suite, or integrity result.
///
/// `Blocked` means execution could not start because a prerequisite was
/// unavailable. `Skipped` means execution was intentionally omitted after
/// cancellation or a failed dependency.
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
///
/// `argv` contains the version command. Successful parsing populates
/// `version`; startup, parsing, dependency, and requirement failures populate
/// `reason` instead.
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
    Suite { id: String },
    Check { id: String },
}

/// Execution context that gives a check result its stable identity.
///
/// Suite checks are scoped by their leaf suite because the same check
/// definition may execute in several working directories. Direct checks use
/// the workspace root and therefore require no suite ID.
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
///
/// The record preserves the invoked argument vector, timing and timeout facts,
/// bounded output, truncation markers, process exit code, and an explanatory
/// reason when no ordinary process result exists.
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

/// Result produced for either a leaf or a composite suite.
///
/// The enum is untagged because each concrete result carries its own fixed
/// `kind` discriminator in the serialized report.
#[derive(Clone, Debug, Serialize)]
#[allow(missing_docs)]
#[serde(untagged)]
pub enum SuiteResult {
    Leaf(LeafSuiteResult),
    Composite(CompositeSuiteResult),
}

impl JsonSchema for SuiteResult {
    fn schema_name() -> std::borrow::Cow<'static, str> {
        "SuiteResult".into()
    }
    fn json_schema(generator: &mut schemars::SchemaGenerator) -> schemars::Schema {
        schemars::json_schema!({"oneOf": [generator.subschema_for::<LeafSuiteResult>(), generator.subschema_for::<CompositeSuiteResult>()]})
    }
}

/// Aggregated result for a leaf suite and its directly owned checks.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct LeafSuiteResult {
    pub id: String,
    pub label: String,
    pub description: String,
    pub kind: LeafKind,
    pub level: usize,
    pub working_directory: String,
    pub check_duration_ms: u64,
    pub summary: Summary,
    pub check_ids: Vec<String>,
}

/// Aggregated result for a composite suite and all reachable leaf checks.
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct CompositeSuiteResult {
    pub id: String,
    pub label: String,
    pub description: String,
    pub kind: CompositeKind,
    pub level: usize,
    pub check_duration_ms: u64,
    pub summary: Summary,
    pub suite_ids: Vec<String>,
}

/// Fixed discriminator serialized by [`LeafSuiteResult`].
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
pub enum LeafKind {
    #[serde(rename = "leaf")]
    Leaf,
}
/// Fixed discriminator serialized by [`CompositeSuiteResult`].
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
pub enum CompositeKind {
    #[serde(rename = "composite")]
    Composite,
}

impl SuiteResult {
    /// Returns the stable suite ID regardless of the concrete result form.
    pub fn id(&self) -> &str {
        match self {
            Self::Leaf(v) => &v.id,
            Self::Composite(v) => &v.id,
        }
    }
    /// Returns the aggregate status counts for this suite.
    pub fn summary(&self) -> &Summary {
        match self {
            Self::Leaf(v) => &v.summary,
            Self::Composite(v) => &v.summary,
        }
    }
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
///
/// Snapshot fields remain absent when the repository provider is unavailable.
/// When both snapshots succeed, `introduced`, `removed`, and `changed` contain
/// Git-visible paths classified by identity and fingerprint comparison.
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

/// Portable version 3 document emitted after a validation run.
///
/// Paths exposed by this contract are workspace-relative. The report combines
/// preflight tools, ordered suite and check results, optional repository
/// integrity, wall-clock timing, and the final [`Summary`].
#[derive(Clone, Debug, Serialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub struct ValidationReport {
    #[schemars(range(min = 3, max = 3))]
    pub schema_version: u32,
    pub selection: ValidationSelection,
    #[schemars(schema_with = "dot_schema")]
    pub workspace_root: String,
    pub started_at_unix_ms: u64,
    pub duration_ms: u64,
    pub tools: Vec<ToolResult>,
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
    ///
    /// Any failure wins over blocked or skipped work. With no failures, either
    /// blocked or skipped work produces [`OverallResult::Blocked`].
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
