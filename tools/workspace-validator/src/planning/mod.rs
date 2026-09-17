//! Immutable planning for suite and direct-check selections.

use crate::{
    config::ValidatedConfig,
    contracts::{config::SuiteConfig, report::ValidationSelection},
    dag::dependency_order,
};
use std::collections::{BTreeMap, BTreeSet, VecDeque};

/// Stable identity for a direct or suite-contextual check execution.
#[derive(Clone, Debug, Eq, Ord, PartialEq, PartialOrd)]
pub enum CheckExecutionKey {
    /// A check executed in the working-directory context of a leaf suite.
    Suite {
        /// Leaf suite that owns this execution.
        suite_id: String,
        /// Reusable check definition being executed.
        check_id: String,
    },
    /// A check executed directly from the workspace root.
    Direct {
        /// Reusable check definition being executed.
        check_id: String,
    },
}

/// Immediate work owned by a planned suite.
#[derive(Clone, Debug)]
pub enum PlannedSuiteKind {
    /// Executable suite with checks and a resolved working directory.
    Leaf {
        /// Check IDs in declared execution order.
        check_ids: Vec<String>,
        /// Canonical directory supplied to subprocesses.
        working_directory: std::path::PathBuf,
        /// Portable workspace-relative directory supplied to reports.
        relative_working_directory: String,
    },
    /// Grouping suite whose immediate work consists of child suites.
    Composite {
        /// Child suite IDs in declared traversal order.
        suite_ids: Vec<String>,
    },
}

/// Suite metadata and graph level prepared for execution and presentation.
#[derive(Clone, Debug)]
pub struct PlannedSuite {
    /// Stable suite ID.
    pub id: String,
    /// Human-readable label copied from the validated contract.
    pub label: String,
    /// Explanation of the suite's validation scope.
    pub description: String,
    /// Immediate work owned by the suite.
    pub kind: PlannedSuiteKind,
    /// Height above leaf level, where leaves are level zero.
    pub level: usize,
}

/// One contextual check invocation in a validation plan.
#[derive(Clone, Debug)]
pub struct PlannedCheckExecution {
    /// Context-sensitive identity used for memoization and result lookup.
    pub key: CheckExecutionKey,
    /// Reusable check definition ID.
    pub check_id: String,
    /// Owning leaf suite, or `None` for a direct check.
    pub suite_id: Option<String>,
}

/// Immutable closure of suites and checks selected for one validation run.
#[derive(Clone, Debug)]
pub struct ValidationPlan {
    /// User selection represented by this plan.
    pub selection: ValidationSelection,
    /// Reachable suites in stable first-visit order.
    pub suites: Vec<PlannedSuite>,
    /// Every contextual check execution reachable from the selection.
    pub check_executions: Vec<PlannedCheckExecution>,
    /// Stable execution ordering of contextual check keys.
    pub check_order: Vec<CheckExecutionKey>,
    /// Check keys contributing to each suite's aggregate result.
    pub descendant_check_executions: BTreeMap<String, Vec<CheckExecutionKey>>,
}

/// Plans the default or explicitly requested suite and its reachable DAG.
pub fn suite(
    validated: &ValidatedConfig,
    requested: Option<&str>,
) -> Result<ValidationPlan, String> {
    let root = requested.unwrap_or(&validated.config.default_suite);
    if !validated.suites.contains_key(root) {
        return Err(format!("suite {root} does not exist"));
    }
    let levels = suite_levels(validated)?;
    // First-visit ordering preserves declaration order while collapsing shared
    // suite references into one planned and memoized execution.
    let mut first_order = Vec::new();
    let mut seen = BTreeSet::new();
    let mut stack = vec![root.to_string()];
    while let Some(id) = stack.pop() {
        if !seen.insert(id.clone()) {
            continue;
        }
        first_order.push(id.clone());
        for child in validated.suites[&id].suites().iter().rev() {
            stack.push(child.clone());
        }
    }
    let suites = first_order
        .iter()
        .map(|id| {
            let definition = &validated.suites[id];
            PlannedSuite {
                id: id.clone(),
                label: definition.label().into(),
                description: definition.description().into(),
                kind: match definition {
                    SuiteConfig::Leaf(leaf) => {
                        let directory = &validated.leaf_directories[id];
                        PlannedSuiteKind::Leaf {
                            check_ids: leaf.checks.clone(),
                            working_directory: directory.absolute.clone(),
                            relative_working_directory: directory.relative.clone(),
                        }
                    }
                    SuiteConfig::Composite(composite) => PlannedSuiteKind::Composite {
                        suite_ids: composite.suites.clone(),
                    },
                },
                level: levels[id],
            }
        })
        .collect::<Vec<_>>();
    let mut check_executions = Vec::new();
    let mut check_order = Vec::new();
    for planned in &suites {
        if let PlannedSuiteKind::Leaf { check_ids, .. } = &planned.kind {
            for check_id in check_ids {
                let key = CheckExecutionKey::Suite {
                    suite_id: planned.id.clone(),
                    check_id: check_id.clone(),
                };
                check_order.push(key.clone());
                check_executions.push(PlannedCheckExecution {
                    key,
                    check_id: check_id.clone(),
                    suite_id: Some(planned.id.clone()),
                });
            }
        }
    }
    // Aggregation closures are materialized once during planning so execution
    // never needs to rediscover the graph or double-count shared descendants.
    let mut descendants = BTreeMap::new();
    for suite_id in &first_order {
        let mut keys = Vec::new();
        let mut key_seen = BTreeSet::new();
        let mut suite_seen = BTreeSet::new();
        let mut pending = vec![suite_id.clone()];
        while let Some(id) = pending.pop() {
            if !suite_seen.insert(id.clone()) {
                continue;
            }
            let definition = &validated.suites[&id];
            if definition.is_leaf() {
                for check_id in definition.checks() {
                    let key = CheckExecutionKey::Suite {
                        suite_id: id.clone(),
                        check_id: check_id.clone(),
                    };
                    if key_seen.insert(key.clone()) {
                        keys.push(key);
                    }
                }
            } else {
                for child in definition.suites().iter().rev() {
                    pending.push(child.clone());
                }
            }
        }
        descendants.insert(suite_id.clone(), keys);
    }
    Ok(ValidationPlan {
        selection: ValidationSelection::Suite { id: root.into() },
        suites,
        check_executions,
        check_order,
        descendant_check_executions: descendants,
    })
}

/// Plans a direct check and its dependency closure at the workspace root.
pub fn check(validated: &ValidatedConfig, id: &str) -> Result<ValidationPlan, String> {
    if !validated.checks.contains_key(id) {
        return Err(format!("check {id} does not exist"));
    }
    let graph = validated
        .checks
        .iter()
        .map(|(id, check)| (id.clone(), check.depends_on.clone()))
        .collect();
    let order = dependency_order(id, &graph);
    let check_order: Vec<_> = order
        .iter()
        .map(|check_id| CheckExecutionKey::Direct {
            check_id: check_id.clone(),
        })
        .collect();
    let check_executions = order
        .into_iter()
        .zip(check_order.iter().cloned())
        .map(|(check_id, key)| PlannedCheckExecution {
            key,
            check_id,
            suite_id: None,
        })
        .collect();
    Ok(ValidationPlan {
        selection: ValidationSelection::Check { id: id.into() },
        suites: vec![],
        check_executions,
        check_order,
        descendant_check_executions: BTreeMap::new(),
    })
}

/// Derives each suite level iteratively from its descendants.
pub fn suite_levels(validated: &ValidatedConfig) -> Result<BTreeMap<String, usize>, String> {
    // Levels are derived bottom-up from leaves. This avoids recursive depth and
    // gives a shared child one stable level regardless of how it is reached.
    let mut parents: BTreeMap<String, Vec<String>> = validated
        .suites
        .keys()
        .map(|id| (id.clone(), vec![]))
        .collect();
    let mut remaining = BTreeMap::new();
    let mut max_child = BTreeMap::new();
    let mut queue = VecDeque::new();
    for (id, suite) in &validated.suites {
        remaining.insert(id.clone(), suite.suites().len());
        max_child.insert(id.clone(), 0usize);
        if suite.is_leaf() {
            queue.push_back(id.clone());
        }
        for child in suite.suites() {
            parents.get_mut(child).unwrap().push(id.clone());
        }
    }
    let mut result = BTreeMap::new();
    while let Some(id) = queue.pop_front() {
        let level = if validated.suites[&id].is_leaf() {
            0
        } else {
            max_child[&id] + 1
        };
        result.insert(id.clone(), level);
        for parent in &parents[&id] {
            let current = max_child.get_mut(parent).unwrap();
            *current = (*current).max(level);
            let count = remaining.get_mut(parent).unwrap();
            *count -= 1;
            if *count == 0 {
                queue.push_back(parent.clone());
            }
        }
    }
    if result.len() != validated.suites.len() {
        return Err("suite levels could not be derived".into());
    }
    Ok(result)
}
