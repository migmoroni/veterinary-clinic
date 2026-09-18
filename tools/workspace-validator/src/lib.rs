//! Declarative validation pipelines for heterogeneous workspaces.
//!
//! The crate separates versioned [`contracts`], configuration loading through
//! [`config`], immutable [`planning`], side-effecting [`execution`], and final
//! lifecycle-aware [`reporting`]. Most callers use [`run_cli`]; the public modules remain
//! available for integrations and focused tests that need to compose the same
//! pipeline programmatically.

#![warn(missing_docs)]

mod cli;
mod dag;
mod error;
mod process;

pub mod config;
pub mod contracts;
pub mod execution;
pub mod planning;
pub mod reporting;
pub mod repository;

pub use cli::run_cli;
pub use error::ValidatorError;
