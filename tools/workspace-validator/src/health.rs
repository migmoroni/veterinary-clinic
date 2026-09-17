use crate::{config::ParsedConfig, error::ValidatorError, graph::validate_graph, model::*};
use semver::VersionReq;
use std::{
    collections::{BTreeMap, BTreeSet, VecDeque},
    path::{Component, Path, PathBuf},
};

#[derive(Clone, Debug)]
pub struct EffectiveDirectory {
    pub absolute: PathBuf,
    pub relative: String,
    pub origin: DirectoryOrigin,
}

#[derive(Clone, Debug)]
pub enum DirectoryOrigin {
    Declared,
    Inherited(Vec<String>),
    WorkspaceRoot,
}

#[derive(Debug)]
pub struct ValidatedConfig {
    pub config: Config,
    pub path: PathBuf,
    pub workspace_root: PathBuf,
    pub tools: BTreeMap<String, ToolConfig>,
    pub checks: BTreeMap<String, CheckConfig>,
    pub suites: BTreeMap<String, SuiteConfig>,
    pub directories: BTreeMap<String, EffectiveDirectory>,
}

pub fn load(explicit: Option<&Path>, current: &Path) -> Result<ValidatedConfig, ValidatorError> {
    validate(crate::config::load(explicit, current)?)
}

pub fn validate(parsed: ParsedConfig) -> Result<ValidatedConfig, ValidatorError> {
    let path = parsed.path;
    let config = parsed.config;
    let invalid = |details: Vec<String>| ValidatorError::invalid(&path, details.join("\n"));
    if config.schema_version != CONFIG_SCHEMA_VERSION {
        return Err(invalid(vec![format!(
            "unsupported schemaVersion {}",
            config.schema_version
        )]));
    }
    let config_dir = path
        .parent()
        .ok_or_else(|| invalid(vec!["configuration has no parent".into()]))?;
    let workspace_root = config_dir
        .join(&config.workspace_root)
        .canonicalize()
        .map_err(|e| invalid(vec![format!("invalid workspaceRoot: {e}")]))?;
    if !workspace_root.is_dir() {
        return Err(invalid(vec!["workspaceRoot is not a directory".into()]));
    }
    let tools = collect_unique(config.tools.clone(), |v| &v.id, "tool", &path)?;
    let checks = collect_unique(config.checks.clone(), |v| &v.id, "check", &path)?;
    let suites = collect_unique(config.suites.clone(), |v| v.id(), "suite", &path)?;
    let mut errors = Vec::new();
    if !(4096..=16_777_216).contains(&config.output_limit_bytes) {
        errors.push("outputLimitBytes must be between 4096 and 16777216".into());
    }
    if !suites.contains_key(&config.default_suite) {
        errors.push(format!(
            "default suite {} does not exist",
            config.default_suite
        ));
    }
    for tool in tools.values() {
        valid_id(&tool.id, &mut errors);
        if tool.program.is_empty()
            || has_nul(&tool.program)
            || tool.version_args.iter().any(|v| has_nul(v))
        {
            errors.push(format!(
                "tool {} has an empty program or NUL argument",
                tool.id
            ));
        }
        if let Some(req) = &tool.version_requirement {
            if let Err(error) = VersionReq::parse(req) {
                errors.push(format!(
                    "tool {} has invalid version requirement: {error}",
                    tool.id
                ));
            }
        }
    }
    for check in checks.values() {
        valid_id(&check.id, &mut errors);
        if check.id == "repository.integrity" {
            errors.push("repository.integrity is reserved".into());
        }
        if check.label.trim().is_empty() || check.description.trim().is_empty() {
            errors.push(format!(
                "check {} must have non-blank label and description",
                check.id
            ));
        }
        if check.args.iter().any(|v| has_nul(v)) {
            errors.push(format!("check {} has a NUL argument", check.id));
        }
        if !(1..=86_400).contains(&check.timeout_seconds) {
            errors.push(format!("check {} has an invalid timeout", check.id));
        }
        if !tools.contains_key(&check.tool_id) {
            errors.push(format!(
                "check {} references missing tool {}",
                check.id, check.tool_id
            ));
        }
        for tool in &check.requires_tools {
            if !tools.contains_key(tool) {
                errors.push(format!("check {} references missing tool {tool}", check.id));
            }
        }
    }
    if let Some(repository) = &config.repository {
        if !tools.contains_key(&repository.tool_id) {
            errors.push(format!(
                "repository references missing tool {}",
                repository.tool_id
            ));
        }
    }
    for suite in suites.values() {
        valid_id(suite.id(), &mut errors);
        if suite.label().trim().is_empty() || suite.description().trim().is_empty() {
            errors.push(format!(
                "suite {} must have non-blank label and description",
                suite.id()
            ));
        }
        let members = if suite.is_leaf() {
            suite.checks()
        } else {
            suite.suites()
        };
        if members.is_empty() {
            errors.push(format!(
                "suite {} must contain at least one member",
                suite.id()
            ));
        }
        let mut seen = BTreeSet::new();
        for member in members {
            if !seen.insert(member) {
                errors.push(format!(
                    "suite {} repeats child {member} in its immediate array",
                    suite.id()
                ));
            }
        }
        if suite.is_leaf() {
            let positions: BTreeMap<_, _> = suite
                .checks()
                .iter()
                .enumerate()
                .map(|(i, id)| (id, i))
                .collect();
            for (id, index) in &positions {
                match checks.get(*id) {
                    None => errors.push(format!(
                        "suite {} references missing check {id}",
                        suite.id()
                    )),
                    Some(check) => {
                        for dependency in &check.depends_on {
                            if positions
                                .get(dependency)
                                .is_none_or(|dep_index| dep_index >= index)
                            {
                                errors.push(format!(
                                    "suite {} does not include dependency {dependency} before {id}",
                                    suite.id()
                                ));
                            }
                        }
                    }
                }
            }
        } else {
            for child in suite.suites() {
                if !suites.contains_key(child) {
                    errors.push(format!(
                        "suite {} references missing suite {child}",
                        suite.id()
                    ));
                }
            }
        }
        if let Some(directory) = suite.working_directory() {
            if let Err(error) = validate_relative_path(directory) {
                errors.push(format!("suite {}: {error}", suite.id()));
            }
        }
    }
    let tool_ids = tools.keys().cloned().collect();
    let tool_graph = tools
        .iter()
        .map(|(id, v)| (id.clone(), v.requires_tools.clone()))
        .collect();
    if let Err(error) = validate_graph(&tool_ids, &tool_graph, "tool") {
        errors.push(error);
    }
    let check_ids = checks.keys().cloned().collect();
    let check_graph = checks
        .iter()
        .map(|(id, v)| (id.clone(), v.depends_on.clone()))
        .collect();
    if let Err(error) = validate_graph(&check_ids, &check_graph, "check") {
        errors.push(error);
    }
    let suite_graph: BTreeMap<_, _> = suites
        .iter()
        .map(|(id, v)| (id.clone(), v.suites().to_vec()))
        .collect();
    if let Err(error) = validate_suite_dag(&suite_graph) {
        errors.push(error);
    }
    if !errors.is_empty() {
        return Err(invalid(errors));
    }
    let directories = resolve_directories(&suites, &suite_graph, &workspace_root)
        .map_err(|e| invalid(vec![e]))?;
    Ok(ValidatedConfig {
        config,
        path,
        workspace_root,
        tools,
        checks,
        suites,
        directories,
    })
}

fn resolve_directories(
    suites: &BTreeMap<String, SuiteConfig>,
    graph: &BTreeMap<String, Vec<String>>,
    root: &Path,
) -> Result<BTreeMap<String, EffectiveDirectory>, String> {
    let mut parents: BTreeMap<String, Vec<String>> =
        suites.keys().map(|id| (id.clone(), vec![])).collect();
    let mut indegree: BTreeMap<String, usize> = suites.keys().map(|id| (id.clone(), 0)).collect();
    for (parent, children) in graph {
        for child in children {
            parents.get_mut(child).unwrap().push(parent.clone());
            *indegree.get_mut(child).unwrap() += 1;
        }
    }
    let mut queue: VecDeque<_> = indegree
        .iter()
        .filter(|(_, degree)| **degree == 0)
        .map(|(id, _)| id.clone())
        .collect();
    let mut result = BTreeMap::new();
    while let Some(id) = queue.pop_front() {
        let suite = &suites[&id];
        let effective = if let Some(declared) = suite.working_directory() {
            let absolute = root.join(declared).canonicalize().map_err(|e| {
                format!(
                    "suite {id} has invalid workingDirectory {}: {e}",
                    declared.display()
                )
            })?;
            if !absolute.is_dir() || !absolute.starts_with(root) {
                return Err(format!("suite {id} workingDirectory escapes workspaceRoot"));
            }
            EffectiveDirectory {
                relative: relative_path(root, &absolute),
                absolute,
                origin: DirectoryOrigin::Declared,
            }
        } else {
            let inherited: BTreeSet<_> = parents[&id]
                .iter()
                .filter_map(|p| {
                    result
                        .get(p)
                        .map(|v: &EffectiveDirectory| v.absolute.clone())
                })
                .collect();
            if inherited.len() > 1 {
                return Err(format!(
                    "suite {id} inherits conflicting working directories: {}",
                    inherited
                        .iter()
                        .map(|p| relative_path(root, p))
                        .collect::<Vec<_>>()
                        .join(", ")
                ));
            }
            let absolute = inherited
                .into_iter()
                .next()
                .unwrap_or_else(|| root.to_path_buf());
            let origin = if parents[&id].is_empty() {
                DirectoryOrigin::WorkspaceRoot
            } else {
                DirectoryOrigin::Inherited(parents[&id].clone())
            };
            EffectiveDirectory {
                relative: relative_path(root, &absolute),
                absolute,
                origin,
            }
        };
        result.insert(id.clone(), effective);
        for child in &graph[&id] {
            let degree = indegree.get_mut(child).unwrap();
            *degree -= 1;
            if *degree == 0 {
                queue.push_back(child.clone());
            }
        }
    }
    Ok(result)
}

fn validate_suite_dag(graph: &BTreeMap<String, Vec<String>>) -> Result<(), String> {
    let mut state: BTreeMap<String, u8> = graph.keys().map(|id| (id.clone(), 0)).collect();
    for start in graph.keys() {
        if state[start] != 0 {
            continue;
        }
        let mut stack = vec![(start.clone(), 0usize)];
        let mut path = Vec::new();
        while let Some((id, index)) = stack.pop() {
            if index == 0 {
                state.insert(id.clone(), 1);
                path.push(id.clone());
            }
            if index < graph[&id].len() {
                stack.push((id.clone(), index + 1));
                let child = &graph[&id][index];
                let Some(child_state) = state.get(child).copied() else {
                    continue;
                };
                match child_state {
                    0 => stack.push((child.clone(), 0)),
                    1 => {
                        let at = path.iter().position(|v| v == child).unwrap_or(0);
                        let mut cycle = path[at..].to_vec();
                        cycle.push(child.clone());
                        return Err(format!("suite cycle detected: {}", cycle.join(" -> ")));
                    }
                    _ => {}
                }
            } else {
                state.insert(id.clone(), 2);
                path.pop();
            }
        }
    }
    Ok(())
}

fn validate_relative_path(path: &Path) -> Result<(), String> {
    if path.is_absolute() || path.as_os_str().is_empty() {
        return Err(format!(
            "workingDirectory {} must be a non-empty relative path",
            path.display()
        ));
    }
    if path.to_string_lossy().as_bytes().contains(&0)
        || path.components().any(|c| {
            matches!(
                c,
                Component::ParentDir | Component::RootDir | Component::Prefix(_)
            )
        })
    {
        return Err(format!("workingDirectory {} is unsafe", path.display()));
    }
    Ok(())
}

fn relative_path(root: &Path, absolute: &Path) -> String {
    let relative = absolute.strip_prefix(root).expect("contained path");
    if relative.as_os_str().is_empty() {
        ".".into()
    } else {
        relative
            .components()
            .map(|c| c.as_os_str().to_string_lossy())
            .collect::<Vec<_>>()
            .join("/")
    }
}

fn collect_unique<T: Clone>(
    values: Vec<T>,
    id: impl Fn(&T) -> &str,
    kind: &str,
    path: &Path,
) -> Result<BTreeMap<String, T>, ValidatorError> {
    let mut result = BTreeMap::new();
    for value in values {
        let key = id(&value).to_string();
        if result.insert(key.clone(), value).is_some() {
            return Err(ValidatorError::invalid(
                path,
                format!("duplicate {kind} id {key}"),
            ));
        }
    }
    Ok(result)
}
fn valid_id(id: &str, errors: &mut Vec<String>) {
    if id.is_empty()
        || id.len() > 96
        || !id.bytes().enumerate().all(|(i, b)| {
            (i > 0 || b.is_ascii_lowercase())
                && (b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'.' | b'_' | b'-'))
        })
        || id.ends_with(['.', '_', '-'])
        || id
            .as_bytes()
            .windows(2)
            .any(|w| matches!(w[0], b'.' | b'_' | b'-') && matches!(w[1], b'.' | b'_' | b'-'))
    {
        errors.push(format!("invalid id {id:?}"));
    }
}
fn has_nul(value: &str) -> bool {
    value.as_bytes().contains(&0)
}
