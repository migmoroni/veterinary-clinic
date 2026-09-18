//! CLI parsing, command dispatch, cancellation, and exit-code translation.

mod inspection;

use crate::{
    config::{self, ValidatedConfig},
    contracts::{config::Config, report::ValidationReport},
    error::ValidatorError,
    execution,
    planning::{self, ValidationPlan},
    reporting::{self, theme::ThemeProfile},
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
        /// Enables semantic terminal styling, optionally with an accessibility profile.
        #[arg(
            long,
            value_enum,
            num_args = 0..=1,
            default_missing_value = "standard",
            require_equals = true,
            value_name = "PROFILE"
        )]
        color: Option<ColorProfileArgument>,
    },
    Check {
        check_id: String,
        #[arg(long)]
        config: Option<PathBuf>,
        #[arg(long, value_enum, default_value = "human")]
        format: Format,
        /// Enables semantic terminal styling, optionally with an accessibility profile.
        #[arg(
            long,
            value_enum,
            num_args = 0..=1,
            default_missing_value = "standard",
            require_equals = true,
            value_name = "PROFILE"
        )]
        color: Option<ColorProfileArgument>,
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
enum ColorProfileArgument {
    Standard,
    HighContrast,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
    LowVision,
}

impl From<ColorProfileArgument> for ThemeProfile {
    fn from(value: ColorProfileArgument) -> Self {
        match value {
            ColorProfileArgument::Standard => Self::Standard,
            ColorProfileArgument::HighContrast => Self::HighContrast,
            ColorProfileArgument::Protanopia => Self::Protanopia,
            ColorProfileArgument::Deuteranopia => Self::Deuteranopia,
            ColorProfileArgument::Tritanopia => Self::Tritanopia,
            ColorProfileArgument::Achromatopsia => Self::Achromatopsia,
            ColorProfileArgument::LowVision => Self::LowVision,
        }
    }
}

#[derive(Clone, Copy, ValueEnum)]
enum Contract {
    Config,
    Report,
}

/// Parses process arguments, executes the requested command, and returns its exit status.
pub fn run_cli() -> ExitCode {
    let arguments = std::env::args_os().collect::<Vec<_>>();
    if color_value_without_equals(&arguments) {
        eprintln!("error: named --color profiles require --color=<PROFILE>");
        return ExitCode::from(3);
    }
    let cli = match Cli::try_parse_from(arguments) {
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
    if matches!(
        &cli.command,
        Command::Validate {
            format: Format::Json,
            color: Some(_),
            ..
        } | Command::Check {
            format: Format::Json,
            color: Some(_),
            ..
        }
    ) {
        return Err((
            ValidatorError::Usage("--color cannot be combined with --format=json".into()),
            3,
        ));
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
        Command::Validate {
            target,
            format,
            color,
            ..
        } => {
            let plan = planning::target(&validated, target.as_deref())
                .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?;
            execute_run(&validated, &plan, format, color)
        }
        Command::Check {
            check_id,
            format,
            color,
            ..
        } => {
            let plan = planning::check(&validated, &check_id)
                .map_err(|details| (ValidatorError::invalid(&validated.path, details), 3))?;
            execute_run(&validated, &plan, format, color)
        }
        Command::Schema { .. } => unreachable!(),
    }
}

fn execute_run(
    validated: &ValidatedConfig,
    plan: &ValidationPlan,
    format: Format,
    color: Option<ColorProfileArgument>,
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
    let (outcome, theme) = match format {
        Format::Human => {
            let theme = reporting::theme::Theme::for_profile(
                color.map(ThemeProfile::from).unwrap_or(ThemeProfile::Plain),
            );
            let mut reporter = reporting::execution::TerminalExecutionReporter::new(theme.clone());
            (
                execution::run_with_progress(validated, plan, cancelled, &mut reporter),
                Some(theme),
            )
        }
        Format::Json => (execution::run(validated, plan, cancelled), None),
    };
    let rendered = match format {
        Format::Human => {
            reporting::result::human::render(&outcome.report, theme.as_ref().expect("human theme"))
        }
        Format::Json => reporting::result::json::render(&outcome.report)
            .map_err(|error| (ValidatorError::Internal(error.to_string()), 4))?,
    };
    println!("{rendered}");
    Ok(if outcome.interrupted {
        130
    } else {
        outcome.report.summary.exit_code()
    })
}

fn color_value_without_equals(arguments: &[std::ffi::OsString]) -> bool {
    arguments.windows(2).any(|pair| {
        pair[0] == "--color"
            && pair[1]
                .to_str()
                .is_some_and(|value| ColorProfileArgument::from_str(value, true).is_ok())
    })
}
