use crate::{
    error::ValidatorError,
    graph::dependency_order,
    health::{self, ValidatedConfig},
    model::{Config, SuiteConfig, ValidationReport},
    plan::{self, PlannedSuiteKind},
    report, runner,
};
use clap::{Parser, Subcommand, ValueEnum};
use schemars::schema_for;
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
    path::PathBuf,
    process::ExitCode,
    sync::{atomic::AtomicBool, Arc},
};

#[derive(Parser)]
#[command(
    name = "workspace-validator",
    version,
    about = "Runs declarative workspace validation pipelines"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    Validate {
        suite: Option<String>,
        #[arg(long)]
        config: Option<PathBuf>,
        #[arg(long, value_enum, default_value = "human")]
        format: Format,
    },
    Check {
        check_id: String,
        #[arg(long)]
        config: Option<PathBuf>,
        #[arg(long, value_enum, default_value = "human")]
        format: Format,
    },
    Config {
        #[command(subcommand)]
        command: ConfigCommand,
    },
    List {
        #[arg(long)]
        tree: bool,
        #[arg(long)]
        config: Option<PathBuf>,
    },
    Explain {
        #[command(subcommand)]
        target: ExplainTarget,
    },
    Schema {
        #[arg(value_enum)]
        contract: Contract,
    },
}
#[derive(Subcommand)]
enum ConfigCommand {
    Validate {
        #[arg(long)]
        config: Option<PathBuf>,
    },
}
#[derive(Subcommand)]
enum ExplainTarget {
    Suite {
        suite_id: String,
        #[arg(long)]
        config: Option<PathBuf>,
    },
    Check {
        check_id: String,
        #[arg(long)]
        config: Option<PathBuf>,
    },
}
#[derive(Clone, Copy, ValueEnum)]
enum Format {
    Human,
    Json,
}
#[derive(Clone, Copy, ValueEnum)]
enum Contract {
    Config,
    Report,
}

pub fn run_cli() -> ExitCode {
    let cli = match Cli::try_parse() {
        Ok(v) => v,
        Err(e) => {
            let _ = e.print();
            return ExitCode::from(3);
        }
    };
    match execute(cli) {
        Ok(code) => ExitCode::from(code as u8),
        Err((e, code)) => {
            eprintln!("workspace-validator: {e}");
            ExitCode::from(code)
        }
    }
}

fn execute(cli: Cli) -> Result<i32, (ValidatorError, u8)> {
    if let Command::Schema { contract } = cli.command {
        let schema = match contract {
            Contract::Config => schema_for!(Config),
            Contract::Report => schema_for!(ValidationReport),
        };
        println!(
            "{}",
            serde_json::to_string_pretty(&schema)
                .map_err(|e| (ValidatorError::Internal(e.to_string()), 4))?
        );
        return Ok(0);
    }
    let current =
        std::env::current_dir().map_err(|e| (ValidatorError::Internal(e.to_string()), 4))?;
    let explicit = match &cli.command {
        Command::Validate { config, .. }
        | Command::Check { config, .. }
        | Command::List { config, .. } => config.as_deref(),
        Command::Config {
            command: ConfigCommand::Validate { config },
        } => config.as_deref(),
        Command::Explain { target } => match target {
            ExplainTarget::Suite { config, .. } | ExplainTarget::Check { config, .. } => {
                config.as_deref()
            }
        },
        Command::Schema { .. } => unreachable!(),
    };
    let validated = health::load(explicit, &current).map_err(|e| (e, 3))?;
    match cli.command {
        Command::Config { .. } => {
            let distinct = validated
                .leaf_directories
                .values()
                .map(|v| &v.absolute)
                .collect::<BTreeSet<_>>()
                .len();
            println!("Configuration: {}\nworkspaceRoot: {}\nTools: {}\nChecks: {}\nSuites: {}\nLeaf suites: {}\nEffective leaf directories: {}",validated.path.display(),validated.workspace_root.display(),validated.tools.len(),validated.checks.len(),validated.suites.len(),validated.leaf_directories.len(),distinct);
            Ok(0)
        }
        Command::List { tree, .. } => {
            list(&validated, tree);
            Ok(0)
        }
        Command::Explain { target } => {
            match target {
                ExplainTarget::Suite { suite_id, .. } => explain_suite(&validated, &suite_id)
                    .map_err(|d| (ValidatorError::invalid(&validated.path, d), 3))?,
                ExplainTarget::Check { check_id, .. } => explain_check(&validated, &check_id)
                    .map_err(|d| (ValidatorError::invalid(&validated.path, d), 3))?,
            };
            Ok(0)
        }
        Command::Validate { suite, format, .. } => {
            let plan = plan::suite(&validated, suite.as_deref())
                .map_err(|d| (ValidatorError::invalid(&validated.path, d), 3))?;
            execute_run(&validated, &plan, format)
        }
        Command::Check {
            check_id, format, ..
        } => {
            let plan = plan::check(&validated, &check_id)
                .map_err(|d| (ValidatorError::invalid(&validated.path, d), 3))?;
            execute_run(&validated, &plan, format)
        }
        Command::Schema { .. } => unreachable!(),
    }
}

fn execute_run(
    validated: &ValidatedConfig,
    plan: &plan::ValidationPlan,
    format: Format,
) -> Result<i32, (ValidatorError, u8)> {
    let cancelled = Arc::new(AtomicBool::new(false));
    let signal = cancelled.clone();
    ctrlc::set_handler(move || signal.store(true, std::sync::atomic::Ordering::SeqCst)).map_err(
        |e| {
            (
                ValidatorError::Internal(format!("cannot install signal handler: {e}")),
                4,
            )
        },
    )?;
    let outcome = match format {
        Format::Human => {
            let mut progress = report::terminal::TerminalProgress::new();
            runner::run_with_progress(validated, plan, cancelled, &mut progress)
        }
        Format::Json => runner::run(validated, plan, cancelled),
    };
    let rendered = match format {
        Format::Human => report::human(&outcome.report),
        Format::Json => report::json(&outcome.report)
            .map_err(|e| (ValidatorError::Internal(e.to_string()), 4))?,
    };
    println!("{rendered}");
    Ok(if outcome.interrupted {
        130
    } else {
        outcome.report.summary.exit_code()
    })
}

fn list(validated: &ValidatedConfig, tree: bool) {
    println!("Default suite: {}", validated.config.default_suite);
    println!("Suites:");
    let levels = plan::suite_levels(validated).expect("healthy suite graph");
    for suite in validated.suites.values() {
        match suite {
            SuiteConfig::Leaf(_) => println!(
                "  N{} {} - {} [{}]",
                levels[suite.id()],
                suite.id(),
                suite.label(),
                validated.leaf_directories[suite.id()].relative
            ),
            SuiteConfig::Composite(_) => {
                println!(
                    "  N{} {} - {}",
                    levels[suite.id()],
                    suite.id(),
                    suite.label()
                )
            }
        }
    }
    if tree {
        println!("Tree:");
        let plan = plan::suite(validated, None).expect("healthy default suite");
        print_tree(&plan, &validated.config.default_suite);
    }
    println!("Checks:");
    for check in validated.checks.values() {
        println!("  {} - {}", check.id, check.label)
    }
    println!("Tools:");
    for tool in validated.tools.values() {
        println!("  {} - {}", tool.id, tool.program)
    }
}
fn print_tree(plan: &plan::ValidationPlan, root: &str) {
    let suites: BTreeMap<_, _> = plan
        .suites
        .iter()
        .map(|suite| (suite.id.as_str(), suite))
        .collect();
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
        println!(
            "{}N{} {}{}{}",
            tree_indent(depth),
            suite.level,
            id,
            directory,
            if reused { " (shared)" } else { "" }
        );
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
                    println!("{}- {check}", tree_indent(depth + 1));
                }
            }
        }
    }
}
fn explain_suite(validated: &ValidatedConfig, id: &str) -> Result<(), String> {
    let plan = plan::suite(validated, Some(id))?;
    let suite = plan.suites.iter().find(|v| v.id == id).unwrap();
    let definition = &validated.suites[id];
    println!(
        "{} - {}\n{}\nLevel: {}",
        id, suite.label, suite.description, suite.level
    );
    match (definition, &suite.kind) {
        (
            SuiteConfig::Leaf(leaf),
            PlannedSuiteKind::Leaf {
                check_ids,
                relative_working_directory,
                ..
            },
        ) => {
            println!(
                "Kind: leaf\nDeclared directory: {}\nEffective directory: {}",
                leaf.working_directory
                    .as_ref()
                    .map_or("<workspace root>".into(), |v| v.display().to_string()),
                relative_working_directory
            );
            debug_assert_eq!(check_ids, leaf.checks.as_slice());
        }
        (SuiteConfig::Composite(_), PlannedSuiteKind::Composite { suite_ids }) => {
            println!("Kind: composite\nSuites:");
            for child in suite_ids {
                println!("  {child}");
            }
        }
        _ => unreachable!("validated suite form and plan kind agree"),
    }
    println!("Membership paths:");
    print_membership_paths(validated, id);
    println!("Reachable hierarchy:");
    print_tree(&plan, id);
    println!("Commands:");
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
            println!(
                "  {} / {} @ {}: {}",
                planned.id,
                check_id,
                relative_working_directory,
                command(&validated.tools[&check.tool_id].program, &check.args)
            );
        }
    }
    println!("Required tools:");
    for tool_id in required_tools(validated, &plan) {
        let tool = &validated.tools[&tool_id];
        let requirement = tool
            .version_requirement
            .as_deref()
            .map_or_else(String::new, |value| format!(" ({value})"));
        println!("  {}: {}{}", tool.id, tool.program, requirement);
    }
    Ok(())
}
fn explain_check(validated: &ValidatedConfig, id: &str) -> Result<(), String> {
    let check = validated
        .checks
        .get(id)
        .ok_or_else(|| format!("check {id} does not exist"))?;
    let closure = plan::check(validated, id)?;
    println!("{} - {}\n{}\nTool: {}\nCommand: {} {}\nDirect directory: .\nTimeout: {} s\nDependencies: {:?}\nLeaf suites:",id,check.label,check.description,check.tool_id,validated.tools[&check.tool_id].program,check.args.join(" "),check.timeout_seconds,closure.check_executions.iter().filter(|v|v.check_id!=id).map(|v|&v.check_id).collect::<Vec<_>>());
    for suite in validated
        .suites
        .values()
        .filter(|s| s.is_leaf() && s.checks().iter().any(|v| v == id))
    {
        println!(
            "  {} @ {}",
            suite.id(),
            validated.leaf_directories[suite.id()].relative
        )
    }
    Ok(())
}

fn print_membership_paths(validated: &ValidatedConfig, target: &str) {
    struct Frame {
        id: String,
        next_parent: usize,
        emitted_root: bool,
    }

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
                println!("  {path}");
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
}

fn required_tools(validated: &ValidatedConfig, plan: &plan::ValidationPlan) -> Vec<String> {
    let graph: BTreeMap<_, _> = validated
        .tools
        .iter()
        .map(|(id, tool)| (id.clone(), tool.requires_tools.clone()))
        .collect();
    let mut seen = BTreeSet::new();
    let mut result = Vec::new();
    for execution in &plan.check_executions {
        let check = &validated.checks[&execution.check_id];
        for tool_id in std::iter::once(&check.tool_id).chain(&check.requires_tools) {
            for dependency in dependency_order(tool_id, &graph) {
                if seen.insert(dependency.clone()) {
                    result.push(dependency);
                }
            }
        }
    }
    if let Some(repository) = &validated.config.repository {
        for dependency in dependency_order(&repository.tool_id, &graph) {
            if seen.insert(dependency.clone()) {
                result.push(dependency);
            }
        }
    }
    result
}

fn command(program: &str, args: &[String]) -> String {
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
