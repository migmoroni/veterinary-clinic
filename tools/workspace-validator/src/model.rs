use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, path::PathBuf};

pub const CONFIG_SCHEMA_VERSION: u32 = 2;
pub const REPORT_SCHEMA_VERSION: u32 = 2;
const ID_PATTERN: &str = r"^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$";

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Config {
    #[serde(rename = "$schema", default)]
    pub schema: Option<String>,
    #[schemars(range(min = 2, max = 2))]
    pub schema_version: u32,
    pub workspace_root: PathBuf,
    #[schemars(regex(pattern = ID_PATTERN))]
    pub default_suite: String,
    #[schemars(range(min = 4096, max = 16_777_216))]
    pub output_limit_bytes: usize,
    #[serde(default)]
    pub repository: Option<RepositoryConfig>,
    pub tools: Vec<ToolConfig>,
    pub checks: Vec<CheckConfig>,
    pub suites: Vec<SuiteConfig>,
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct RepositoryConfig {
    pub provider: RepositoryProvider,
    #[schemars(regex(pattern = ID_PATTERN))]
    pub tool_id: String,
    pub detect_mutations: bool,
}

#[derive(Clone, Debug, Deserialize, JsonSchema, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum RepositoryProvider {
    Git,
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct ToolConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(length(min = 1), regex(pattern = r"^[^\u0000]*$"))]
    pub program: String,
    #[schemars(inner(regex(pattern = ID_PATTERN)))]
    pub requires_tools: Vec<String>,
    #[schemars(inner(regex(pattern = r"^[^\u0000]*$")))]
    pub version_args: Vec<String>,
    pub version_parser: VersionParser,
    #[serde(default)]
    pub version_requirement: Option<String>,
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase")]
pub enum VersionParser {
    FirstSemver,
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct CheckConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[schemars(regex(pattern = ID_PATTERN))]
    pub tool_id: String,
    #[schemars(inner(regex(pattern = r"^[^\u0000]*$")))]
    pub args: Vec<String>,
    #[schemars(inner(regex(pattern = ID_PATTERN)))]
    pub requires_tools: Vec<String>,
    #[schemars(inner(regex(pattern = ID_PATTERN)))]
    pub depends_on: Vec<String>,
    #[schemars(range(min = 1, max = 86_400))]
    pub timeout_seconds: u64,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(untagged)]
pub enum SuiteConfig {
    Leaf(LeafSuiteConfig),
    Composite(CompositeSuiteConfig),
}

impl JsonSchema for SuiteConfig {
    fn schema_name() -> std::borrow::Cow<'static, str> {
        "SuiteConfig".into()
    }
    fn json_schema(generator: &mut schemars::SchemaGenerator) -> schemars::Schema {
        schemars::json_schema!({"oneOf": [generator.subschema_for::<LeafSuiteConfig>(), generator.subschema_for::<CompositeSuiteConfig>()]})
    }
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct LeafSuiteConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[serde(default)]
    pub working_directory: Option<PathBuf>,
    #[schemars(length(min = 1), inner(regex(pattern = ID_PATTERN)))]
    pub checks: Vec<String>,
}

#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct CompositeSuiteConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[serde(default)]
    pub working_directory: Option<PathBuf>,
    #[schemars(length(min = 1), inner(regex(pattern = ID_PATTERN)))]
    pub suites: Vec<String>,
}

impl SuiteConfig {
    pub fn id(&self) -> &str {
        match self {
            Self::Leaf(v) => &v.id,
            Self::Composite(v) => &v.id,
        }
    }
    pub fn label(&self) -> &str {
        match self {
            Self::Leaf(v) => &v.label,
            Self::Composite(v) => &v.label,
        }
    }
    pub fn description(&self) -> &str {
        match self {
            Self::Leaf(v) => &v.description,
            Self::Composite(v) => &v.description,
        }
    }
    pub fn working_directory(&self) -> Option<&PathBuf> {
        match self {
            Self::Leaf(v) => v.working_directory.as_ref(),
            Self::Composite(v) => v.working_directory.as_ref(),
        }
    }
    pub fn checks(&self) -> &[String] {
        match self {
            Self::Leaf(v) => &v.checks,
            Self::Composite(_) => &[],
        }
    }
    pub fn suites(&self) -> &[String] {
        match self {
            Self::Composite(v) => &v.suites,
            Self::Leaf(_) => &[],
        }
    }
    pub fn is_leaf(&self) -> bool {
        matches!(self, Self::Leaf(_))
    }
}

#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum Status {
    Pass,
    Fail,
    Blocked,
    Skipped,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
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

#[derive(Clone, Debug, Eq, Ord, PartialEq, PartialOrd)]
pub enum CheckExecutionKey {
    Suite { suite_id: String, check_id: String },
    Direct { check_id: String },
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum ValidationSelection {
    Suite { id: String },
    Check { id: String },
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum CheckContext {
    Suite {
        #[serde(rename = "suiteId")]
        suite_id: String,
    },
    Direct,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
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

#[derive(Clone, Debug, Serialize)]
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

#[derive(Clone, Debug, Serialize, JsonSchema)]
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

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct CompositeSuiteResult {
    pub id: String,
    pub label: String,
    pub description: String,
    pub kind: CompositeKind,
    pub level: usize,
    pub working_directory: String,
    pub check_duration_ms: u64,
    pub summary: Summary,
    pub suite_ids: Vec<String>,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
pub enum LeafKind {
    #[serde(rename = "leaf")]
    Leaf,
}
#[derive(Clone, Debug, Serialize, JsonSchema)]
pub enum CompositeKind {
    #[serde(rename = "composite")]
    Composite,
}

impl SuiteResult {
    pub fn id(&self) -> &str {
        match self {
            Self::Leaf(v) => &v.id,
            Self::Composite(v) => &v.id,
        }
    }
    pub fn summary(&self) -> &Summary {
        match self {
            Self::Leaf(v) => &v.summary,
            Self::Composite(v) => &v.summary,
        }
    }
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(rename_all = "camelCase")]
pub struct RepositoryIntegrityResult {
    pub id: String,
    pub label: String,
    pub status: Status,
    pub duration_ms: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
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

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum OverallResult {
    Pass,
    Fail,
    Blocked,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(rename_all = "camelCase")]
pub struct Summary {
    pub pass: usize,
    pub fail: usize,
    pub blocked: usize,
    pub skipped: usize,
    pub result: OverallResult,
}

#[derive(Clone, Debug, Serialize, JsonSchema)]
#[serde(rename_all = "camelCase")]
pub struct ValidationReport {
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
    pub fn exit_code(&self) -> i32 {
        match self.result {
            OverallResult::Pass => 0,
            OverallResult::Fail => 1,
            OverallResult::Blocked => 2,
        }
    }
}
