//! Presentation boundaries for validation execution and completed results.
//!
//! Active runs publish transient progress through [`execution`]. Immutable
//! reports are rendered only after completion through [`result`]. Shared text
//! formatting remains private to this module tree.

/// Interactive presentation of an active validation run.
pub mod execution;
/// Rendering of an immutable completed validation report.
pub mod result;
/// Accessible visual profiles shared by human presentation stages.
pub mod theme;

mod format;
