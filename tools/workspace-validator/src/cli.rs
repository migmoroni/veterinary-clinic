use crate::{
    error::ValidatorError,
    health::{self, DirectoryOrigin, ValidatedConfig},
    model::{Config, ValidationReport},
    plan, report, runner,
};
use clap::{Parser, Subcommand, ValueEnum};
use schemars::schema_for;
use std::{
    collections::BTreeSet,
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
                .directories
                .values()
                .map(|v| &v.absolute)
                .collect::<BTreeSet<_>>()
                .len();
            println!("Configuration: {}\nworkspaceRoot: {}\nTools: {}\nChecks: {}\nSuites: {}\nEffective directories: {}",validated.path.display(),validated.workspace_root.display(),validated.tools.len(),validated.checks.len(),validated.suites.len(),distinct);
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
    for suite in validated.suites.values() {
        let plan = plan::suite(validated, Some(suite.id())).expect("healthy suite");
        let own = plan.suites.iter().find(|v| v.id == suite.id()).unwrap();
        println!(
            "  N{} {} - {} [{}]",
            own.level,
            suite.id(),
            suite.label(),
            own.relative_working_directory
        )
    }
    if tree {
        println!("Tree:");
        let plan = plan::suite(validated, None).expect("healthy default suite");
        print_tree(
            &plan,
            &validated.config.default_suite,
            0,
            &mut BTreeSet::new(),
        );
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
fn print_tree(plan: &plan::ValidationPlan, id: &str, depth: usize, seen: &mut BTreeSet<String>) {
    let suite = plan.suites.iter().find(|v| v.id == id).unwrap();
    let reused = !seen.insert(id.into());
    println!(
        "{}N{} {}{}",
        "  ".repeat(depth),
        suite.level,
        id,
        if reused { " (shared)" } else { "" }
    );
    if !reused {
        for child in &suite.suite_ids {
            print_tree(plan, child, depth + 1, seen)
        }
        for check in &suite.check_ids {
            println!(
                "{}- {check} @ {}",
                "  ".repeat(depth + 1),
                suite.relative_working_directory
            )
        }
    }
}
fn explain_suite(validated: &ValidatedConfig, id: &str) -> Result<(), String> {
    let plan = plan::suite(validated, Some(id))?;
    let suite = plan.suites.iter().find(|v| v.id == id).unwrap();
    let definition = &validated.suites[id];
    let origin = match &validated.directories[id].origin {
        DirectoryOrigin::Declared => "declared".into(),
        DirectoryOrigin::WorkspaceRoot => "workspace root".into(),
        DirectoryOrigin::Inherited(p) => format!("inherited from {}", p.join(", ")),
    };
    println!("{} - {}\n{}\nKind: {:?}\nLevel: {}\nDeclared directory: {}\nEffective directory: {} ({})\nPaths: {:?}\nCommands:",id,suite.label,suite.description,suite.kind,suite.level,definition.working_directory().map_or("<none>".into(),|v|v.display().to_string()),suite.relative_working_directory,origin,plan.paths.get(id));
    for execution in &plan.check_executions {
        let check = &validated.checks[&execution.check_id];
        println!(
            "  {}: {} {}",
            execution.check_id,
            validated.tools[&check.tool_id].program,
            check.args.join(" ")
        )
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
            validated.directories[suite.id()].relative
        )
    }
    Ok(())
}
