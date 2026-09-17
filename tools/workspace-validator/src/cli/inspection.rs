//! Read-only CLI inspection of validated configuration and execution plans.
//!
//! Functions in this module write to an injected destination and never start
//! tools, capture repository state, or execute checks.

use crate::{
    config::ValidatedConfig,
    contracts::config::SuiteConfig,
    execution,
    planning::{self, PlannedSuiteKind, ValidationPlan},
};
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write as _,
    io::Write,
};

pub(super) fn config_validate(
    validated: &ValidatedConfig,
    output: &mut impl Write,
) -> Result<(), String> {
    let distinct = validated
        .leaf_directories
        .values()
        .map(|directory| &directory.absolute)
        .collect::<BTreeSet<_>>()
        .len();
    writeln!(
        output,
        "Configuration: {}\nworkspaceRoot: {}\nTools: {}\nChecks: {}\nSuites: {}\nLeaf suites: {}\nEffective leaf directories: {}",
        validated.path.display(),
        validated.workspace_root.display(),
        validated.tools.len(),
        validated.checks.len(),
        validated.suites.len(),
        validated.leaf_directories.len(),
        distinct
    )
    .map_err(|error| error.to_string())
}

pub(super) fn list(
    validated: &ValidatedConfig,
    tree: bool,
    output: &mut impl Write,
) -> Result<(), String> {
    writeln!(output, "Default suite: {}", validated.config.default_suite)
        .map_err(|error| error.to_string())?;
    writeln!(output, "Suites:").map_err(|error| error.to_string())?;
    let levels = planning::suite_levels(validated).expect("healthy suite graph");
    for suite in validated.suites.values() {
        match suite {
            SuiteConfig::Leaf(_) => writeln!(
                output,
                "  N{} {} - {} [{}]",
                levels[suite.id()],
                suite.id(),
                suite.label(),
                validated.leaf_directories[suite.id()].relative
            ),
            SuiteConfig::Composite(_) => writeln!(
                output,
                "  N{} {} - {}",
                levels[suite.id()],
                suite.id(),
                suite.label()
            ),
        }
        .map_err(|error| error.to_string())?;
    }
    if tree {
        writeln!(output, "Tree:").map_err(|error| error.to_string())?;
        let plan = planning::suite(validated, None).expect("healthy default suite");
        print_tree(&plan, &validated.config.default_suite, output)?;
    }
    writeln!(output, "Checks:").map_err(|error| error.to_string())?;
    for check in validated.checks.values() {
        writeln!(output, "  {} - {}", check.id, check.label).map_err(|error| error.to_string())?;
    }
    writeln!(output, "Tools:").map_err(|error| error.to_string())?;
    for tool in validated.tools.values() {
        writeln!(output, "  {} - {}", tool.id, tool.program).map_err(|error| error.to_string())?;
    }
    Ok(())
}

pub(super) fn explain_suite(
    validated: &ValidatedConfig,
    id: &str,
    output: &mut impl Write,
) -> Result<(), String> {
    let plan = planning::suite(validated, Some(id))?;
    let suite = plan.suites.iter().find(|suite| suite.id == id).unwrap();
    let definition = &validated.suites[id];
    writeln!(
        output,
        "{} - {}\n{}\nLevel: {}",
        id, suite.label, suite.description, suite.level
    )
    .map_err(|error| error.to_string())?;
    match (definition, &suite.kind) {
        (
            SuiteConfig::Leaf(leaf),
            PlannedSuiteKind::Leaf {
                check_ids,
                relative_working_directory,
                ..
            },
        ) => {
            writeln!(
                output,
                "Kind: leaf\nDeclared directory: {}\nEffective directory: {}",
                leaf.working_directory
                    .as_ref()
                    .map_or("<workspace root>".into(), |value| value
                        .display()
                        .to_string()),
                relative_working_directory
            )
            .map_err(|error| error.to_string())?;
            debug_assert_eq!(check_ids, leaf.checks.as_slice());
        }
        (SuiteConfig::Composite(_), PlannedSuiteKind::Composite { suite_ids }) => {
            writeln!(output, "Kind: composite\nSuites:").map_err(|error| error.to_string())?;
            for child in suite_ids {
                writeln!(output, "  {child}").map_err(|error| error.to_string())?;
            }
        }
        _ => unreachable!("validated suite form and plan kind agree"),
    }
    writeln!(output, "Membership paths:").map_err(|error| error.to_string())?;
    print_membership_paths(validated, id, output)?;
    writeln!(output, "Reachable hierarchy:").map_err(|error| error.to_string())?;
    print_tree(&plan, id, output)?;
    writeln!(output, "Commands:").map_err(|error| error.to_string())?;
    for planned in &plan.suites {
        let PlannedSuiteKind::Leaf {
            check_ids,
            relative_working_directory,
            ..
        } = &planned.kind
        else {
            continue;
        };
        for check_id in check_ids {
            let check = &validated.checks[check_id];
            writeln!(
                output,
                "  {} / {} @ {}: {}",
                planned.id,
                check_id,
                relative_working_directory,
                command(&validated.tools[&check.tool_id].program, &check.args)
            )
            .map_err(|error| error.to_string())?;
        }
    }
    writeln!(output, "Required tools:").map_err(|error| error.to_string())?;
    let check_ids = plan
        .check_executions
        .iter()
        .map(|execution| execution.check_id.clone())
        .collect::<Vec<_>>();
    for tool_id in execution::necessary_tool_ids(validated, &check_ids) {
        let tool = &validated.tools[&tool_id];
        let requirement = tool
            .version_requirement
            .as_deref()
            .map_or_else(String::new, |value| format!(" ({value})"));
        writeln!(output, "  {}: {}{}", tool.id, tool.program, requirement)
            .map_err(|error| error.to_string())?;
    }
    Ok(())
}

pub(super) fn explain_check(
    validated: &ValidatedConfig,
    id: &str,
    output: &mut impl Write,
) -> Result<(), String> {
    let check = validated
        .checks
        .get(id)
        .ok_or_else(|| format!("check {id} does not exist"))?;
    let closure = planning::check(validated, id)?;
    writeln!(
        output,
        "{} - {}\n{}\nTool: {}\nCommand: {} {}\nDirect directory: .\nTimeout: {} s\nDependencies: {:?}\nLeaf suites:",
        id,
        check.label,
        check.description,
        check.tool_id,
        validated.tools[&check.tool_id].program,
        check.args.join(" "),
        check.timeout_seconds,
        closure
            .check_executions
            .iter()
            .filter(|execution| execution.check_id != id)
            .map(|execution| &execution.check_id)
            .collect::<Vec<_>>()
    )
    .map_err(|error| error.to_string())?;
    for suite in validated
        .suites
        .values()
        .filter(|suite| suite.is_leaf() && suite.checks().iter().any(|check_id| check_id == id))
    {
        writeln!(
            output,
            "  {} @ {}",
            suite.id(),
            validated.leaf_directories[suite.id()].relative
        )
        .map_err(|error| error.to_string())?;
    }
    Ok(())
}

fn print_tree(plan: &ValidationPlan, root: &str, output: &mut impl Write) -> Result<(), String> {
    let suites: BTreeMap<_, _> = plan
        .suites
        .iter()
        .map(|suite| (suite.id.as_str(), suite))
        .collect();
    // The plan is a DAG, not necessarily a tree. First visits expand children;
    // later paths remain visible and are explicitly marked as shared.
    let mut seen = BTreeSet::new();
    let mut stack = vec![(root.to_string(), 0usize)];
    while let Some((id, depth)) = stack.pop() {
        let suite = suites[&id.as_str()];
        let reused = !seen.insert(id.clone());
        let directory = match &suite.kind {
            PlannedSuiteKind::Leaf {
                relative_working_directory,
                ..
            } => format!(" [{relative_working_directory}]"),
            PlannedSuiteKind::Composite { .. } => String::new(),
        };
        writeln!(
            output,
            "{}N{} {}{}{}",
            tree_indent(depth),
            suite.level,
            id,
            directory,
            if reused { " (shared)" } else { "" }
        )
        .map_err(|error| error.to_string())?;
        if reused {
            continue;
        }
        match &suite.kind {
            PlannedSuiteKind::Composite { suite_ids } => {
                for child in suite_ids.iter().rev() {
                    stack.push((child.clone(), depth + 1));
                }
            }
            PlannedSuiteKind::Leaf { check_ids, .. } => {
                for check in check_ids {
                    writeln!(output, "{}- {check}", tree_indent(depth + 1))
                        .map_err(|error| error.to_string())?;
                }
            }
        }
    }
    Ok(())
}

fn print_membership_paths(
    validated: &ValidatedConfig,
    target: &str,
    output: &mut impl Write,
) -> Result<(), String> {
    struct Frame {
        id: String,
        next_parent: usize,
        emitted_root: bool,
    }

    // Membership is the reverse of execution reachability. Build parent edges
    // once, then stream each root-to-target path without retaining all paths.
    let mut parents: BTreeMap<String, Vec<String>> = validated
        .suites
        .keys()
        .map(|id| (id.clone(), Vec::new()))
        .collect();
    for (parent, suite) in &validated.suites {
        for child in suite.suites() {
            parents.get_mut(child).unwrap().push(parent.clone());
        }
    }

    // Explicit frames preserve each parent's next position while avoiding
    // recursion on deeply nested user-defined suite graphs.
    let mut reversed_path = vec![target.to_string()];
    let mut stack = vec![Frame {
        id: target.to_string(),
        next_parent: 0,
        emitted_root: false,
    }];
    while let Some(frame) = stack.last_mut() {
        let node_parents = &parents[&frame.id];
        if node_parents.is_empty() {
            if !frame.emitted_root {
                let path = reversed_path
                    .iter()
                    .rev()
                    .map(String::as_str)
                    .collect::<Vec<_>>()
                    .join(" -> ");
                writeln!(output, "  {path}").map_err(|error| error.to_string())?;
                frame.emitted_root = true;
                continue;
            }
        } else if frame.next_parent < node_parents.len() {
            let parent = node_parents[frame.next_parent].clone();
            frame.next_parent += 1;
            reversed_path.push(parent.clone());
            stack.push(Frame {
                id: parent,
                next_parent: 0,
                emitted_root: false,
            });
            continue;
        }
        stack.pop();
        reversed_path.pop();
    }
    Ok(())
}

fn command(program: &str, args: &[String]) -> String {
    // Debug string escaping is presentation only; execution still passes the
    // original argument vector directly to `Command` without a shell.
    let mut rendered = format!("{program:?}");
    for argument in args {
        let _ = write!(rendered, " {argument:?}");
    }
    rendered
}

fn tree_indent(depth: usize) -> String {
    const MAX_VISIBLE_DEPTH: usize = 32;
    if depth <= MAX_VISIBLE_DEPTH {
        "  ".repeat(depth)
    } else {
        format!(
            "{}...(+{}) ",
            "  ".repeat(MAX_VISIBLE_DEPTH),
            depth - MAX_VISIBLE_DEPTH
        )
    }
}
