use crate::{
    graph::dependency_order,
    health::ValidatedConfig,
    model::{CheckExecutionKey, ValidationSelection},
};
use std::collections::{BTreeMap, BTreeSet, VecDeque};

#[derive(Clone, Debug)]
pub enum PlannedSuiteKind {
    Leaf {
        check_ids: Vec<String>,
        working_directory: std::path::PathBuf,
        relative_working_directory: String,
    },
    Composite {
        suite_ids: Vec<String>,
    },
}

#[derive(Clone, Debug)]
pub struct PlannedSuite {
    pub id: String,
    pub label: String,
    pub description: String,
    pub kind: PlannedSuiteKind,
    pub level: usize,
}

#[derive(Clone, Debug)]
pub struct PlannedCheckExecution {
    pub key: CheckExecutionKey,
    pub check_id: String,
    pub suite_id: Option<String>,
}

#[derive(Clone, Debug)]
pub struct ValidationPlan {
    pub selection: ValidationSelection,
    pub suites: Vec<PlannedSuite>,
    pub check_executions: Vec<PlannedCheckExecution>,
    pub check_order: Vec<CheckExecutionKey>,
    pub descendant_check_executions: BTreeMap<String, Vec<CheckExecutionKey>>,
    pub paths: BTreeMap<String, Vec<Vec<String>>>,
}

pub fn suite(
    validated: &ValidatedConfig,
    requested: Option<&str>,
) -> Result<ValidationPlan, String> {
    let root = requested.unwrap_or(&validated.config.default_suite);
    if !validated.suites.contains_key(root) {
        return Err(format!("suite {root} does not exist"));
    }
    let levels = levels(validated)?;
    let mut first_order = Vec::new();
    let mut seen = BTreeSet::new();
    let mut paths: BTreeMap<String, Vec<Vec<String>>> = BTreeMap::new();
    let mut stack = vec![(root.to_string(), vec![root.to_string()])];
    while let Some((id, path)) = stack.pop() {
        paths.entry(id.clone()).or_default().push(path.clone());
        if seen.insert(id.clone()) {
            first_order.push(id.clone());
        }
        for child in validated.suites[&id].suites().iter().rev() {
            let mut child_path = path.clone();
            child_path.push(child.clone());
            stack.push((child.clone(), child_path));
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
                    crate::model::SuiteConfig::Leaf(leaf) => {
                        let directory = &validated.leaf_directories[id];
                        PlannedSuiteKind::Leaf {
                            check_ids: leaf.checks.clone(),
                            working_directory: directory.absolute.clone(),
                            relative_working_directory: directory.relative.clone(),
                        }
                    }
                    crate::model::SuiteConfig::Composite(composite) => {
                        PlannedSuiteKind::Composite {
                            suite_ids: composite.suites.clone(),
                        }
                    }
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
        paths,
    })
}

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
        paths: BTreeMap::new(),
    })
}

fn levels(validated: &ValidatedConfig) -> Result<BTreeMap<String, usize>, String> {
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
