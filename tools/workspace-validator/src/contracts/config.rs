//! Version 6 configuration document types.
//!
//! Documented schema types override `schemars` metadata with empty values so
//! Rustdoc can evolve without changing the checked-in versioned JSON Schema.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, path::PathBuf};

/// Configuration schema version accepted by this crate.
pub const CONFIG_SCHEMA_VERSION: u32 = 6;
const ID_PATTERN: &str = r"^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$";

/// Complete version 6 configuration document.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Config {
    #[serde(rename = "$schema", default)]
    pub schema: Option<String>,
    #[schemars(range(min = 6, max = 6))]
    pub schema_version: u32,
    pub workspace_root: PathBuf,
    #[schemars(regex(pattern = ID_PATTERN))]
    pub default_group: String,
    #[schemars(range(min = 4096, max = 16_777_216))]
    pub output_limit_bytes: usize,
    #[serde(default)]
    pub repository: Option<RepositoryConfig>,
    pub tools: Vec<ToolConfig>,
    pub checks: Vec<CheckConfig>,
    pub suites: Vec<SuiteConfig>,
    pub groups: Vec<GroupConfig>,
}

/// Repository mutation detection configured for a validation run.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct RepositoryConfig {
    pub provider: RepositoryProvider,
    #[schemars(regex(pattern = ID_PATTERN))]
    pub tool_id: String,
    pub detect_mutations: bool,
}

/// Repository implementation supported by the versioned contract.
#[derive(Clone, Debug, Deserialize, JsonSchema, Serialize)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub enum RepositoryProvider {
    Git,
}

/// Executable prerequisite available to checks and repository integration.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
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

/// Strategy used to extract a version from prerequisite command output.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase")]
pub enum VersionParser {
    FirstSemver,
}

/// One executable validation operation.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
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
    #[schemars(range(min = 1, max = 86_400))]
    pub timeout_seconds: u64,
}

/// One literal argument or argument sequence bound to a check placeholder.
#[derive(Clone, Debug, Deserialize, JsonSchema, Serialize)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(untagged)]
pub enum ParameterValue {
    Single(String),
    Multiple(Vec<String>),
}

/// One use of a reusable check within a suite.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct SuiteCheckConfig {
    #[schemars(regex(pattern = ID_PATTERN))]
    pub check_id: String,
    #[serde(default)]
    pub parameters: BTreeMap<String, ParameterValue>,
    #[schemars(inner(regex(pattern = ID_PATTERN)))]
    pub depends_on: Vec<String>,
}

/// Executable suite containing checks in one working directory.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct SuiteConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[serde(default)]
    pub working_directory: Option<PathBuf>,
    #[schemars(length(min = 1))]
    pub checks: Vec<SuiteCheckConfig>,
}

/// Ordered composition of groups and executable suites.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct GroupConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[schemars(length(min = 1))]
    pub members: Vec<GroupMemberRef>,
}

/// Typed reference preserving the total order of members in a group.
#[derive(Clone, Debug, Deserialize, Eq, JsonSchema, Ord, PartialEq, PartialOrd, Serialize)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(tag = "kind", rename_all = "lowercase", deny_unknown_fields)]
pub enum GroupMemberRef {
    Group {
        #[schemars(regex(pattern = ID_PATTERN))]
        id: String,
    },
    Suite {
        #[schemars(regex(pattern = ID_PATTERN))]
        id: String,
    },
}

impl GroupMemberRef {
    /// Returns the referenced ID independently of its namespace.
    pub fn id(&self) -> &str {
        match self {
            Self::Group { id } | Self::Suite { id } => id,
        }
    }
}
