//! Human, JSON, and terminal-progress presentation.

/// Final multiline report rendering for interactive output.
pub mod human;
/// `indicatif` implementation of execution progress events.
pub mod terminal;

use crate::contracts::report::{Summary, ValidationReport, ValidationSelection};

const FRAME_WIDTH: usize = 78;

/// Renders the final report as human-readable text.
pub fn human(report: &ValidationReport) -> String {
    human::render(report)
}
/// Serializes the final report as indented JSON.
pub fn json(report: &ValidationReport) -> Result<String, serde_json::Error> {
    serde_json::to_string_pretty(report)
}

pub(crate) fn format_selection(selection: &ValidationSelection) -> String {
    match selection {
        ValidationSelection::Group { id } => format!("group {id}"),
        ValidationSelection::Suite { id } => format!("suite {id}"),
        ValidationSelection::Check { id } => format!("check {id}"),
    }
}

pub(crate) fn format_duration(milliseconds: u64) -> String {
    if milliseconds < 1_000 {
        format!("{milliseconds} ms")
    } else if milliseconds < 60_000 {
        format!("{:.2} s", milliseconds as f64 / 1_000.0)
    } else {
        let minutes = milliseconds / 60_000;
        let seconds = (milliseconds % 60_000) as f64 / 1_000.0;
        format!("{minutes} min {seconds:.1} s")
    }
}

pub(crate) fn format_summary(summary: &Summary) -> String {
    if summary.fail == 0 && summary.blocked == 0 && summary.skipped == 0 {
        return format!(
            "{} {}",
            summary.pass,
            if summary.pass == 1 { "check" } else { "checks" }
        );
    }
    let mut parts = Vec::new();
    for (count, label) in [
        (summary.pass, "pass"),
        (summary.fail, "fail"),
        (summary.blocked, "blocked"),
        (summary.skipped, "skipped"),
    ] {
        if count > 0 {
            parts.push(format!("{count} {label}"));
        }
    }
    parts.join(" · ")
}

/// Builds a stable-width frame rule without relying on terminal width queries.
/// Long labels remain intact and simply omit the decorative tail.
pub(crate) fn frame_rule(edge: char, label: &str) -> String {
    let prefix = format!("{edge}─ {label} ");
    let fill = FRAME_WIDTH.saturating_sub(prefix.chars().count());
    format!("{prefix}{}", "─".repeat(fill))
}

#[cfg(test)]
mod tests {
    use super::{format_duration, format_summary, frame_rule};
    use crate::contracts::report::{Status, Summary};

    #[test]
    fn formats_short_and_long_durations() {
        assert_eq!(format_duration(25), "25 ms");
        assert_eq!(format_duration(1_250), "1.25 s");
        assert_eq!(format_duration(65_400), "1 min 5.4 s");
    }

    #[test]
    fn summary_text_omits_zero_statuses() {
        assert_eq!(
            format_summary(&Summary::from_statuses([Status::Pass, Status::Pass])),
            "2 checks"
        );
        assert_eq!(
            format_summary(&Summary::from_statuses([
                Status::Pass,
                Status::Fail,
                Status::Skipped,
            ])),
            "1 pass · 1 fail · 1 skipped"
        );
    }

    #[test]
    fn frame_rules_have_a_stable_visual_width() {
        assert_eq!(frame_rule('╭', "Workspace Validator").chars().count(), 78);
        assert!(frame_rule('╰', &"x".repeat(100)).ends_with(' '));
    }
}
