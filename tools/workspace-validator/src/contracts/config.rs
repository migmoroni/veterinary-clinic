//! Version 3 configuration document types.
//!
//! Documented schema types override `schemars` metadata with empty values so
//! Rustdoc can evolve without changing the checked-in versioned JSON Schema.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;

/// Configuration schema version accepted by this crate.
pub const CONFIG_SCHEMA_VERSION: u32 = 3;
const ID_PATTERN: &str = r"^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$";

/// Complete version 3 configuration document.
///
/// `workspace_root` anchors every resolved path, `default_suite` selects the
/// validation entry point, and `output_limit_bytes` bounds captured process
/// output. Tools, checks, and suites are declared independently and connected
/// by validated IDs. `repository` enables an additional mutation check around
/// the selected validation run.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Config {
    #[serde(rename = "$schema", default)]
    pub schema: Option<String>,
    #[schemars(range(min = 3, max = 3))]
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

/// Repository mutation detection configured for a validation run.
///
/// `tool_id` identifies the executable provider used to capture snapshots.
/// When `detect_mutations` is enabled, differences between the snapshots
/// contribute a failing synthetic repository result.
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
///
/// `requires_tools` forms a dependency DAG between tools. `version_args` and
/// `version_parser` describe the read-only preflight command, while an optional
/// `version_requirement` constrains the parsed semantic version.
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
///
/// The declared `tool_id` supplies the command, `args` are passed without a
/// shell, and `requires_tools` adds prerequisites that are not invoked as the
/// command itself. `depends_on` controls local check ordering inside a leaf
/// suite. `timeout_seconds` bounds the complete subprocess lifetime.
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
    #[schemars(inner(regex(pattern = ID_PATTERN)))]
    pub depends_on: Vec<String>,
    #[schemars(range(min = 1, max = 86_400))]
    pub timeout_seconds: u64,
}

/// Leaf or composite suite declaration.
///
/// A leaf owns checks and an optional working directory. A composite owns only
/// child suites, allowing the same leaf to be shared by several validation
/// contexts.
#[derive(Clone, Debug, Deserialize)]
#[allow(missing_docs)]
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

/// Leaf suite that executes checks in one resolved directory.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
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

/// Composite suite that groups other suites without executing checks itself.
#[derive(Clone, Debug, Deserialize, JsonSchema)]
#[allow(missing_docs)]
#[schemars(title = "", description = "")]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct CompositeSuiteConfig {
    #[schemars(length(min = 1, max = 96), regex(pattern = ID_PATTERN))]
    pub id: String,
    #[schemars(regex(pattern = r"\S"))]
    pub label: String,
    #[schemars(regex(pattern = r"\S"))]
    pub description: String,
    #[schemars(length(min = 1), inner(regex(pattern = ID_PATTERN)))]
    pub suites: Vec<String>,
}

impl SuiteConfig {
    /// Returns the stable ID shared by both suite forms.
    pub fn id(&self) -> &str {
        match self {
            Self::Leaf(value) => &value.id,
            Self::Composite(value) => &value.id,
        }
    }

    /// Returns the human-readable suite label.
    pub fn label(&self) -> &str {
        match self {
            Self::Leaf(value) => &value.label,
            Self::Composite(value) => &value.label,
        }
    }

    /// Returns the longer explanation of the suite's validation scope.
    pub fn description(&self) -> &str {
        match self {
            Self::Leaf(value) => &value.description,
            Self::Composite(value) => &value.description,
        }
    }

    /// Returns immediate check IDs for a leaf, or an empty slice for a composite.
    pub fn checks(&self) -> &[String] {
        match self {
            Self::Leaf(value) => &value.checks,
            Self::Composite(_) => &[],
        }
    }

    /// Returns immediate child suite IDs for a composite, or an empty slice for a leaf.
    pub fn suites(&self) -> &[String] {
        match self {
            Self::Composite(value) => &value.suites,
            Self::Leaf(_) => &[],
        }
    }

    /// Reports whether this declaration is a leaf suite.
    pub fn is_leaf(&self) -> bool {
        matches!(self, Self::Leaf(_))
    }
}
