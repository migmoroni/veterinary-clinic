//! Immutable planning for group, suite, and direct-check selections.

use crate::{
    config::{parameters, ValidatedConfig},
    contracts::{
        config::{GroupMemberRef, ParameterValue},
        report::ValidationSelection,
    },
};
use std::{
    collections::{BTreeMap, BTreeSet, VecDeque},
    path::PathBuf,
};

/// Stable identity for a direct or suite-contextual check execution.
#[derive(Clone, Debug, Eq, Ord, PartialEq, PartialOrd)]
#[allow(missing_docs)]
pub enum CheckExecutionKey {
    Suite { suite_id: String, check_id: String },
    Direct { check_id: String },
}

/// Typed node carried by active execution paths.
#[derive(Clone, Debug, Eq, PartialEq)]
#[allow(missing_docs)]
pub enum ExecutionNodeRef {
    Group { id: String },
    Suite { id: String },
}

impl ExecutionNodeRef {
    /// Returns the referenced group or suite ID.
    pub fn id(&self) -> &str {
        match self {
            Self::Group { id } | Self::Suite { id } => id,
        }
    }
}

/// Group metadata and ordered members prepared for execution.
#[derive(Clone, Debug)]
#[allow(missing_docs)]
pub struct PlannedGroup {
    pub id: String,
    pub label: String,
    pub description: String,
    pub members: Vec<GroupMemberRef>,
    pub level: usize,
}

/// Executable suite metadata with a resolved working directory.
#[derive(Clone, Debug)]
#[allow(missing_docs)]
pub struct PlannedSuite {
    pub id: String,
    pub label: String,
    pub description: String,
    pub checks: Vec<PlannedSuiteCheck>,
    pub working_directory: PathBuf,
    pub relative_working_directory: String,
}

/// Resolved arguments, bindings, and dependencies for one reusable check.
#[derive(Clone, Debug)]
#[allow(missing_docs)]
pub struct PlannedSuiteCheck {
    pub check_id: String,
    pub arguments: Vec<String>,
    pub parameters: BTreeMap<String, ParameterValue>,
    pub depends_on: Vec<String>,
}

/// One contextual check invocation in a validation plan.
#[derive(Clone, Debug)]
#[allow(missing_docs)]
pub struct PlannedCheckExecution {
    pub key: CheckExecutionKey,
    pub check_id: String,
    pub suite_id: Option<String>,
}

/// Immutable closure selected for one validation run.
#[derive(Clone, Debug)]
#[allow(missing_docs)]
pub struct ValidationPlan {
    pub selection: ValidationSelection,
    pub groups: Vec<PlannedGroup>,
    pub suites: Vec<PlannedSuite>,
    pub check_executions: Vec<PlannedCheckExecution>,
    pub check_order: Vec<CheckExecutionKey>,
    pub descendant_check_executions: BTreeMap<String, Vec<CheckExecutionKey>>,
    pub suite_check_executions: BTreeMap<String, Vec<CheckExecutionKey>>,
}

/// Plans the default group or an explicitly requested group or suite.
pub fn target(
    validated: &ValidatedConfig,
    requested: Option<&str>,
) -> Result<ValidationPlan, String> {
    let id = requested.unwrap_or(&validated.config.default_group);
    if validated.groups.contains_key(id) {
        group(validated, id)
    } else if validated.suites.contains_key(id) {
        suite(validated, id)
    } else {
        Err(format!("group or suite {id} does not exist"))
    }
}

/// Plans an explicitly selected group and its reachable members.
pub fn group(validated: &ValidatedConfig, root: &str) -> Result<ValidationPlan, String> {
    if !validated.groups.contains_key(root) {
        return Err(format!("group {root} does not exist"));
    }
    let levels = group_levels(validated)?;
    let mut group_order = Vec::new();
    let mut suite_order = Vec::new();
    let mut seen_groups = BTreeSet::new();
    let mut seen_suites = BTreeSet::new();
    let mut stack = vec![GroupMemberRef::Group { id: root.into() }];
    while let Some(member) = stack.pop() {
        match member {
            GroupMemberRef::Group { id } => {
                if !seen_groups.insert(id.clone()) {
                    continue;
                }
                group_order.push(id.clone());
                for child in validated.groups[&id].members.iter().rev() {
                    stack.push(child.clone());
                }
            }
            GroupMemberRef::Suite { id } => {
                if seen_suites.insert(id.clone()) {
                    suite_order.push(id);
                }
            }
        }
    }
    build_plan(
        validated,
        ValidationSelection::Group { id: root.into() },
        group_order,
        suite_order,
        &levels,
    )
}

/// Plans an explicitly selected executable suite without creating a group.
pub fn suite(validated: &ValidatedConfig, id: &str) -> Result<ValidationPlan, String> {
    if !validated.suites.contains_key(id) {
        return Err(format!("suite {id} does not exist"));
    }
    build_plan(
        validated,
        ValidationSelection::Suite { id: id.into() },
        Vec::new(),
        vec![id.into()],
        &BTreeMap::new(),
    )
}

fn build_plan(
    validated: &ValidatedConfig,
    selection: ValidationSelection,
    group_order: Vec<String>,
    suite_order: Vec<String>,
    levels: &BTreeMap<String, usize>,
) -> Result<ValidationPlan, String> {
    let groups = group_order
        .iter()
        .map(|id| {
            let definition = &validated.groups[id];
            PlannedGroup {
                id: id.clone(),
                label: definition.label.clone(),
                description: definition.description.clone(),
                members: definition.members.clone(),
                level: levels[id],
            }
        })
        .collect();
    let suites = suite_order
        .iter()
        .map(|id| {
            let definition = &validated.suites[id];
            let directory = &validated.suite_directories[id];
            PlannedSuite {
                id: id.clone(),
                label: definition.label.clone(),
                description: definition.description.clone(),
                checks: definition
                    .checks
                    .iter()
                    .map(|invocation| PlannedSuiteCheck {
                        check_id: invocation.check_id.clone(),
                        arguments: parameters::expand(
                            &validated.checks[&invocation.check_id].args,
                            &invocation.parameters,
                        ),
                        parameters: invocation.parameters.clone(),
                        depends_on: invocation.depends_on.clone(),
                    })
                    .collect(),
                working_directory: directory.absolute.clone(),
                relative_working_directory: directory.relative.clone(),
            }
        })
        .collect::<Vec<_>>();
    let mut check_executions = Vec::new();
    let mut check_order = Vec::new();
    let mut suite_check_executions = BTreeMap::new();
    for suite in &suites {
        let keys = suite
            .checks
            .iter()
            .map(|invocation| CheckExecutionKey::Suite {
                suite_id: suite.id.clone(),
                check_id: invocation.check_id.clone(),
            })
            .collect::<Vec<_>>();
        for (invocation, key) in suite.checks.iter().zip(keys.iter().cloned()) {
            check_order.push(key.clone());
            check_executions.push(PlannedCheckExecution {
                key,
                check_id: invocation.check_id.clone(),
                suite_id: Some(suite.id.clone()),
            });
        }
        suite_check_executions.insert(suite.id.clone(), keys);
    }

    let mut descendant_check_executions = BTreeMap::new();
    for group_id in &group_order {
        let mut keys = Vec::new();
        let mut seen_keys = BTreeSet::new();
        let mut seen_groups = BTreeSet::new();
        let mut seen_suites = BTreeSet::new();
        let mut pending = vec![GroupMemberRef::Group {
            id: group_id.clone(),
        }];
        while let Some(member) = pending.pop() {
            match member {
                GroupMemberRef::Group { id } => {
                    if seen_groups.insert(id.clone()) {
                        for child in validated.groups[&id].members.iter().rev() {
                            pending.push(child.clone());
                        }
                    }
                }
                GroupMemberRef::Suite { id } => {
                    if seen_suites.insert(id.clone()) {
                        for key in &suite_check_executions[&id] {
                            if seen_keys.insert(key.clone()) {
                                keys.push(key.clone());
                            }
                        }
                    }
                }
            }
        }
        descendant_check_executions.insert(group_id.clone(), keys);
    }
    Ok(ValidationPlan {
        selection,
        groups,
        suites,
        check_executions,
        check_order,
        descendant_check_executions,
        suite_check_executions,
    })
}

/// Plans a direct check whose placeholders are omitted at the workspace root.
pub fn check(validated: &ValidatedConfig, id: &str) -> Result<ValidationPlan, String> {
    if !validated.checks.contains_key(id) {
        return Err(format!("check {id} does not exist"));
    }
    let key = CheckExecutionKey::Direct {
        check_id: id.into(),
    };
    let check_order = vec![key.clone()];
    let check_executions = vec![PlannedCheckExecution {
        key,
        check_id: id.into(),
        suite_id: None,
    }];
    Ok(ValidationPlan {
        selection: ValidationSelection::Check { id: id.into() },
        groups: Vec::new(),
        suites: Vec::new(),
        check_executions,
        check_order,
        descendant_check_executions: BTreeMap::new(),
        suite_check_executions: BTreeMap::new(),
    })
}

/// Derives group levels from typed members without recursive traversal.
pub fn group_levels(validated: &ValidatedConfig) -> Result<BTreeMap<String, usize>, String> {
    let mut parents: BTreeMap<String, Vec<String>> = validated
        .groups
        .keys()
        .map(|id| (id.clone(), Vec::new()))
        .collect();
    let mut remaining = BTreeMap::new();
    let mut max_member_level = BTreeMap::new();
    let mut queue = VecDeque::new();
    for (id, group) in &validated.groups {
        let child_groups = group
            .members
            .iter()
            .filter_map(|member| match member {
                GroupMemberRef::Group { id } => Some(id),
                GroupMemberRef::Suite { .. } => None,
            })
            .collect::<Vec<_>>();
        remaining.insert(id.clone(), child_groups.len());
        max_member_level.insert(id.clone(), 0usize);
        if child_groups.is_empty() {
            queue.push_back(id.clone());
        }
        for child in child_groups {
            parents.get_mut(child).unwrap().push(id.clone());
        }
    }
    let mut result = BTreeMap::new();
    while let Some(id) = queue.pop_front() {
        let level = max_member_level[&id] + 1;
        result.insert(id.clone(), level);
        for parent in &parents[&id] {
            let current = max_member_level.get_mut(parent).unwrap();
            *current = (*current).max(level);
            let count = remaining.get_mut(parent).unwrap();
            *count -= 1;
            if *count == 0 {
                queue.push_back(parent.clone());
            }
        }
    }
    if result.len() != validated.groups.len() {
        return Err("group levels could not be derived".into());
    }
    Ok(result)
}
