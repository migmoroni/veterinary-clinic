//! CLI parsing, command dispatch, cancellation, and exit-code translation.

mod inspection;

use crate::{
    config::{self, ValidatedConfig},
    contracts::{config::Config, report::ValidationReport},
    error::ValidatorError,
    execution,
    planning::{self, ValidationPlan},
    reporting,
};
use clap::{Parser, Subcommand, ValueEnum};
use schemars::schema_for;
use std::{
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
        /// Group or suite ID; defaults to the configured default group.
        target: Option<String>,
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
    Group {
        group_id: String,
        #[arg(long)]
        config: Option<PathBuf>,
    },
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

/// Parses process arguments, executes the requested command, and returns its exit status.
pub fn run_cli() -> ExitCode {
    let cli = match Cli::try_parse() {
        Ok(value) => value,
        Err(error) => {
            let _ = error.print();
            return ExitCode::from(3);
        }
    };
    match execute(cli) {
        Ok(code) => ExitCode::from(code as u8),
        Err((error, code)) => {
            eprintln!("workspace-validator: {error}");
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
                .map_err(|error| (ValidatorError::Internal(error.to_string()), 4))?
        );
        return Ok(0);
    }
    let current = std::env::current_dir()
        .map_err(|error| (ValidatorError::Internal(error.to_string()), 4))?;
    let explicit = match &cli.command {
        Command::Validate { config, .. }
        | Command::Check { config, .. }
        | Command::List { config, .. } => config.as_deref(),
        Command::Config {
            command: ConfigCommand::Validate { config },
        } => config.as_deref(),
        Command::Explain { target } => match target {
            ExplainTarget::Group { config, .. }
            | ExplainTarget::Suite { config, .. }
            | ExplainTarget::Check { config, .. } => config.as_deref(),
        },
        Command::Schema { .. } => unreachable!(),
    };
    let validated = config::load(explicit, &current).map_err(|error| (error, 3))?;
    let mut stdout = std::io::stdout().lock();
    match cli.command {
        Command::Config { .. } => {
            inspection::config_validate(&validated, &mut stdout)
                .map_err(|error| (ValidatorError::Internal(error), 4))?;
            Ok(0)
        }
        Command::List { tree, .. } => {
            inspection::list(&validated, tree, &mut stdout)
                .map_err(|error| (ValidatorError::Internal(error), 4))?;
            Ok(0)
        }
        Command::Explain { target } => {
            match target {
                ExplainTarget::Group { group_id, .. } => {
                    inspection::explain_group(&validated, &group_id, &mut stdout)
                        .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?
                }
                ExplainTarget::Suite { suite_id, .. } => {
                    inspection::explain_suite(&validated, &suite_id, &mut stdout)
                        .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?
                }
                ExplainTarget::Check { check_id, .. } => {
                    inspection::explain_check(&validated, &check_id, &mut stdout)
                        .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?
                }
            };
            Ok(0)
        }
        Command::Validate { target, format, .. } => {
            let plan = planning::target(&validated, target.as_deref())
                .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?;
            execute_run(&validated, &plan, format)
        }
        Command::Check {
            check_id, format, ..
        } => {
            let plan = planning::check(&validated, &check_id)
                .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?;
            execute_run(&validated, &plan, format)
        }
        Command::Schema { .. } => unreachable!(),
    }
}

fn execute_run(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    format: Format,
) -> Result<i32, (ValidatorError, u8)> {
    let cancelled = Arc::new(AtomicBool::new(false));
    let signal = cancelled.clone();
    // The signal handler only flips an atomic flag; process-group termination
    // remains owned by the executor where child lifecycle is available.
    ctrlc::set_handler(move || signal.store(true, std::sync::atomic::Ordering::SeqCst)).map_err(
        |error| {
            (
                ValidatorError::Internal(format!("cannot install signal handler: {error}")),
                4,
            )
        },
    )?;
    let outcome = match format {
        Format::Human => {
            let mut progress = reporting::terminal::TerminalProgress::new();
            execution::run_with_progress(validated, plan, cancelled, &mut progress)
        }
        Format::Json => execution::run(validated, plan, cancelled),
    };
    let rendered = match format {
        Format::Human => reporting::human(&outcome.report),
        Format::Json => reporting::json(&outcome.report)
            .map_err(|error| (ValidatorError::Internal(error.to_string()), 4))?,
    };
    println!("{rendered}");
    Ok(if outcome.interrupted {
        130
    } else {
        outcome.report.summary.exit_code()
    })
}
