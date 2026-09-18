//! Accessible, opt-in visual themes for human reporting.
//!
//! Themes style semantic roles while all meaning remains available through
//! explicit text, hierarchy, and structural markers.

use console::{Attribute, Color, Style};

const FRAME_WIDTH: usize = 78;

/// Visual profile selected for both active execution and completed results.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ThemeProfile {
    /// Text without ANSI colors or typographic attributes.
    Plain,
    /// Familiar terminal colors with explicit textual labels.
    Standard,
    /// Strong weight and attributes that do not rely on hue alone.
    HighContrast,
    /// Palette avoiding red-green distinctions for reduced red perception.
    Protanopia,
    /// Palette avoiding red-green distinctions for reduced green perception.
    Deuteranopia,
    /// Palette avoiding blue-green, purple-red, and yellow-pink distinctions.
    Tritanopia,
    /// Attribute-only presentation without chromatic hues.
    Achromatopsia,
    /// High-intensity presentation without dim text.
    LowVision,
}

/// Resolved local theme with no process-global styling state.
#[derive(Clone)]
pub struct Theme {
    profile: ThemeProfile,
    palette: &'static Palette,
}

impl Theme {
    /// Creates the default presentation that emits no ANSI styling.
    pub fn plain() -> Self {
        Self::for_profile(ThemeProfile::Plain)
    }

    /// Resolves every semantic role for the selected profile.
    pub fn for_profile(profile: ThemeProfile) -> Self {
        let palette = match profile {
            ThemeProfile::Plain => &PLAIN,
            ThemeProfile::Standard => &STANDARD,
            ThemeProfile::HighContrast => &HIGH_CONTRAST,
            ThemeProfile::Protanopia => &PROTANOPIA,
            ThemeProfile::Deuteranopia => &DEUTERANOPIA,
            ThemeProfile::Tritanopia => &TRITANOPIA,
            ThemeProfile::Achromatopsia => &ACHROMATOPSIA,
            ThemeProfile::LowVision => &LOW_VISION,
        };
        Self { profile, palette }
    }

    /// Returns the profile represented by this resolved theme.
    pub fn profile(&self) -> ThemeProfile {
        self.profile
    }

    pub(super) fn paint(&self, role: Role, text: impl std::fmt::Display) -> String {
        let style = self.palette.styles[role as usize];
        if style == plain() {
            return text.to_string();
        }
        style
            .console_style(self.profile != ThemeProfile::Plain)
            .apply_to(text)
            .to_string()
    }

    pub(super) fn indicatif_modifier(&self, role: Role) -> String {
        self.palette.styles[role as usize].indicatif_modifier()
    }

    /// Renders one frame line while styling its structural and textual parts
    /// independently. This keeps corners and rules in the profile's border
    /// color without allowing the label style to leak into them.
    pub(super) fn frame_rule(&self, edge: char, label: &str, label_role: Role) -> String {
        let leading = format!("{edge}─ ");
        let occupied = leading.chars().count() + label.chars().count() + 1;
        let trailing = format!(" {}", "─".repeat(FRAME_WIDTH.saturating_sub(occupied)));

        format!(
            "{}{}{}",
            self.paint(Role::Border, leading),
            self.paint(label_role, label),
            self.paint(Role::Border, trailing)
        )
    }
}

#[derive(Clone, Copy, Debug)]
#[repr(usize)]
pub(super) enum Role {
    Heading,
    Section,
    Border,
    Metadata,
    Duration,
    Path,
    Shared,
    Tool,
    Group,
    Suite,
    Check,
    Gate,
    Success,
    Failure,
    Blocked,
    Skipped,
    DiagnosticLabel,
    DiagnosticContent,
    ActiveSpinner,
    ProgressComplete,
    ProgressPending,
}

impl Role {
    const ALL: [Self; 21] = [
        Self::Heading,
        Self::Section,
        Self::Border,
        Self::Metadata,
        Self::Duration,
        Self::Path,
        Self::Shared,
        Self::Tool,
        Self::Group,
        Self::Suite,
        Self::Check,
        Self::Gate,
        Self::Success,
        Self::Failure,
        Self::Blocked,
        Self::Skipped,
        Self::DiagnosticLabel,
        Self::DiagnosticContent,
        Self::ActiveSpinner,
        Self::ProgressComplete,
        Self::ProgressPending,
    ];
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum TerminalColor {
    Red,
    Green,
    Yellow,
    Blue,
    Magenta,
    Cyan,
    White,
}

impl TerminalColor {
    const fn console(self) -> Color {
        match self {
            Self::Red => Color::Red,
            Self::Green => Color::Green,
            Self::Yellow => Color::Yellow,
            Self::Blue => Color::Blue,
            Self::Magenta => Color::Magenta,
            Self::Cyan => Color::Cyan,
            Self::White => Color::White,
        }
    }

    const fn indicatif(self) -> &'static str {
        match self {
            Self::Red => "red",
            Self::Green => "green",
            Self::Yellow => "yellow",
            Self::Blue => "blue",
            Self::Magenta => "magenta",
            Self::Cyan => "cyan",
            Self::White => "white",
        }
    }
}

const BOLD: u8 = 1 << 0;
const DIM: u8 = 1 << 1;
const UNDERLINE: u8 = 1 << 2;
const REVERSE: u8 = 1 << 3;
const BRIGHT: u8 = 1 << 4;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
struct StyleSpec {
    foreground: Option<TerminalColor>,
    attributes: u8,
}

impl StyleSpec {
    fn console_style(self, force: bool) -> Style {
        let mut style = Style::new().force_styling(force);
        if let Some(color) = self.foreground {
            style = style.fg(color.console());
        }
        for (flag, attribute) in [
            (BOLD, Attribute::Bold),
            (DIM, Attribute::Dim),
            (UNDERLINE, Attribute::Underlined),
            (REVERSE, Attribute::Reverse),
        ] {
            if self.attributes & flag != 0 {
                style = style.attr(attribute);
            }
        }
        if self.attributes & BRIGHT != 0 {
            style = style.bright();
        }
        style
    }

    fn indicatif_modifier(self) -> String {
        let mut parts = Vec::new();
        if let Some(color) = self.foreground {
            parts.push(color.indicatif());
        }
        for (flag, name) in [
            (BOLD, "bold"),
            (DIM, "dim"),
            (UNDERLINE, "underlined"),
            (REVERSE, "reverse"),
            (BRIGHT, "bright"),
        ] {
            if self.attributes & flag != 0 {
                parts.push(name);
            }
        }
        if parts.is_empty() {
            String::new()
        } else {
            format!(".{}", parts.join("."))
        }
    }
}

#[derive(Debug)]
struct Palette {
    styles: [StyleSpec; Role::ALL.len()],
}

const fn plain() -> StyleSpec {
    StyleSpec {
        foreground: None,
        attributes: 0,
    }
}

const fn color(foreground: TerminalColor, attributes: u8) -> StyleSpec {
    StyleSpec {
        foreground: Some(foreground),
        attributes,
    }
}

const fn attributes(attributes: u8) -> StyleSpec {
    StyleSpec {
        foreground: None,
        attributes,
    }
}

// Entries follow `Role::ALL`; every profile therefore decides every role.
const PLAIN: Palette = Palette {
    styles: [plain(); Role::ALL.len()],
};

const STANDARD: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD),
        color(TerminalColor::Cyan, BOLD),
        plain(),
        color(TerminalColor::Cyan, 0),
        color(TerminalColor::White, DIM),
        color(TerminalColor::Blue, 0),
        color(TerminalColor::Magenta, UNDERLINE),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Blue, BOLD),
        color(TerminalColor::Magenta, BOLD),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::Green, BOLD),
        color(TerminalColor::Red, BOLD | UNDERLINE),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::Yellow, UNDERLINE),
        color(TerminalColor::Red, BOLD),
        color(TerminalColor::White, 0),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Green, BOLD),
        color(TerminalColor::Blue, DIM),
    ],
};

const HIGH_CONTRAST: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT | UNDERLINE),
        color(TerminalColor::Cyan, BRIGHT),
        color(TerminalColor::White, BOLD),
        color(TerminalColor::White, BRIGHT),
        color(TerminalColor::Cyan, BRIGHT | UNDERLINE),
        color(TerminalColor::Magenta, BOLD | UNDERLINE),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::Magenta, BOLD | BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::Yellow, BOLD | BRIGHT),
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::Yellow, BOLD | REVERSE),
        color(TerminalColor::Cyan, BOLD | UNDERLINE),
        color(TerminalColor::White, UNDERLINE),
        color(TerminalColor::Yellow, BOLD | UNDERLINE),
        color(TerminalColor::White, BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::White, BRIGHT),
    ],
};

const PROTANOPIA: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD),
        color(TerminalColor::Cyan, BOLD),
        plain(),
        color(TerminalColor::Cyan, 0),
        color(TerminalColor::White, DIM),
        color(TerminalColor::Blue, UNDERLINE),
        color(TerminalColor::Magenta, UNDERLINE),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Blue, BOLD),
        color(TerminalColor::Magenta, BOLD),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::Blue, BOLD),
        color(TerminalColor::Yellow, BOLD | REVERSE | UNDERLINE),
        color(TerminalColor::Magenta, BOLD),
        color(TerminalColor::Cyan, UNDERLINE),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::White, 0),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Blue, BOLD),
        color(TerminalColor::White, DIM),
    ],
};

const DEUTERANOPIA: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD),
        color(TerminalColor::Blue, BOLD),
        plain(),
        color(TerminalColor::Cyan, 0),
        color(TerminalColor::White, DIM),
        color(TerminalColor::Blue, UNDERLINE),
        color(TerminalColor::Magenta, UNDERLINE),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Blue, BOLD),
        color(TerminalColor::Magenta, BOLD),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Magenta, BOLD | REVERSE | UNDERLINE),
        color(TerminalColor::Yellow, BOLD),
        color(TerminalColor::Blue, UNDERLINE),
        color(TerminalColor::Magenta, BOLD),
        color(TerminalColor::White, 0),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::Cyan, BOLD),
        color(TerminalColor::White, DIM),
    ],
};

const TRITANOPIA: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::White, BOLD | UNDERLINE),
        plain(),
        color(TerminalColor::White, 0),
        color(TerminalColor::White, DIM),
        color(TerminalColor::White, UNDERLINE),
        color(TerminalColor::White, REVERSE),
        color(TerminalColor::White, BOLD),
        color(TerminalColor::White, BOLD | UNDERLINE),
        color(TerminalColor::White, BOLD | REVERSE),
        color(TerminalColor::White, UNDERLINE),
        color(TerminalColor::Red, BOLD),
        color(TerminalColor::White, BOLD),
        color(TerminalColor::Red, BOLD | REVERSE | UNDERLINE),
        color(TerminalColor::White, BOLD | UNDERLINE),
        color(TerminalColor::White, REVERSE),
        color(TerminalColor::Red, BOLD | UNDERLINE),
        color(TerminalColor::White, 0),
        color(TerminalColor::White, BOLD),
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::White, DIM),
    ],
};

const ACHROMATOPSIA: Palette = Palette {
    styles: [
        attributes(BOLD),
        attributes(BOLD | UNDERLINE),
        plain(),
        attributes(UNDERLINE),
        attributes(DIM),
        attributes(UNDERLINE),
        attributes(REVERSE),
        attributes(BOLD),
        attributes(BOLD | UNDERLINE),
        attributes(BOLD | REVERSE),
        attributes(UNDERLINE),
        attributes(BOLD | REVERSE),
        attributes(BOLD),
        attributes(BOLD | REVERSE | UNDERLINE),
        attributes(BOLD | UNDERLINE),
        attributes(REVERSE),
        attributes(BOLD | UNDERLINE),
        attributes(BOLD),
        attributes(BOLD),
        attributes(BOLD | REVERSE),
        attributes(DIM),
    ],
};

const LOW_VISION: Palette = Palette {
    styles: [
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT | UNDERLINE),
        plain(),
        color(TerminalColor::White, BOLD),
        color(TerminalColor::White, BRIGHT),
        color(TerminalColor::Cyan, BRIGHT | UNDERLINE),
        color(TerminalColor::Magenta, BOLD | BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::White, BOLD | BRIGHT),
        color(TerminalColor::Magenta, BOLD | BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::Yellow, BOLD | BRIGHT),
        color(TerminalColor::Green, BOLD | BRIGHT),
        color(TerminalColor::Red, BOLD | BRIGHT | REVERSE),
        color(TerminalColor::Yellow, BOLD | BRIGHT | UNDERLINE),
        color(TerminalColor::White, BRIGHT | UNDERLINE),
        color(TerminalColor::Red, BOLD | BRIGHT | UNDERLINE),
        color(TerminalColor::White, BRIGHT),
        color(TerminalColor::Cyan, BOLD | BRIGHT),
        color(TerminalColor::Green, BOLD | BRIGHT),
        color(TerminalColor::White, BRIGHT),
    ],
};

#[cfg(test)]
mod tests {
    use super::{
        plain, Role, TerminalColor, Theme, ThemeProfile, ACHROMATOPSIA, BRIGHT, DEUTERANOPIA, DIM,
        HIGH_CONTRAST, LOW_VISION, PROTANOPIA, TRITANOPIA,
    };
    use console::{measure_text_width, strip_ansi_codes};

    const COLORED: [ThemeProfile; 7] = [
        ThemeProfile::Standard,
        ThemeProfile::HighContrast,
        ThemeProfile::Protanopia,
        ThemeProfile::Deuteranopia,
        ThemeProfile::Tritanopia,
        ThemeProfile::Achromatopsia,
        ThemeProfile::LowVision,
    ];

    #[test]
    fn plain_never_emits_ansi_and_styles_do_not_leak_between_instances() {
        let colored = Theme::for_profile(ThemeProfile::Standard);
        assert!(colored.paint(Role::Failure, "FAIL").contains('\u{1b}'));
        let plain = Theme::plain();
        for role in Role::ALL {
            assert_eq!(plain.paint(role, "token"), "token");
        }
        assert_eq!(plain.profile(), ThemeProfile::Plain);
    }

    #[test]
    fn every_colored_profile_styles_each_non_structural_role() {
        for profile in COLORED {
            let theme = Theme::for_profile(profile);
            for role in Role::ALL
                .into_iter()
                .filter(|role| !matches!(role, Role::Border))
            {
                assert!(theme.paint(role, "token").contains('\u{1b}'));
            }
        }
    }

    #[test]
    fn borders_follow_the_terminal_default_except_in_high_contrast() {
        for profile in [
            ThemeProfile::Standard,
            ThemeProfile::Protanopia,
            ThemeProfile::Deuteranopia,
            ThemeProfile::Tritanopia,
            ThemeProfile::Achromatopsia,
            ThemeProfile::LowVision,
        ] {
            let theme = Theme::for_profile(profile);
            assert_eq!(theme.palette.styles[Role::Border as usize], plain());
            assert_eq!(theme.paint(Role::Border, "│"), "│");
        }

        let high_contrast = Theme::for_profile(ThemeProfile::HighContrast);
        let border = high_contrast.palette.styles[Role::Border as usize];
        assert_eq!(border.foreground, Some(TerminalColor::Cyan));
        assert_eq!(border.attributes, BRIGHT);
    }

    #[test]
    fn frame_rules_style_one_visual_line_without_coloring_default_borders() {
        let standard = Theme::for_profile(ThemeProfile::Standard);
        let line = standard.frame_rule('├', "Tools", Role::Section);
        assert!(!line.starts_with('\u{1b}'));
        assert!(!line.contains('\n'));
        assert_eq!(measure_text_width(&line), 78);
        assert_eq!(strip_ansi_codes(&line).chars().count(), 78);
        assert!(strip_ansi_codes(&line).starts_with("├─ Tools "));

        let high_contrast = Theme::for_profile(ThemeProfile::HighContrast);
        let line = high_contrast.frame_rule('╭', "Workspace Validator", Role::Heading);
        assert!(line.starts_with('\u{1b}'));
        assert!(!line.contains('\n'));
        assert_eq!(measure_text_width(&line), 78);
        assert_eq!(strip_ansi_codes(&line).chars().count(), 78);
    }

    #[test]
    fn achromatopsia_uses_attributes_without_hue() {
        assert!(ACHROMATOPSIA
            .styles
            .iter()
            .all(|style| style.foreground.is_none()));
    }

    #[test]
    fn contrast_profiles_never_use_dim() {
        for palette in [&HIGH_CONTRAST, &LOW_VISION] {
            assert!(palette
                .styles
                .iter()
                .all(|style| style.attributes & DIM == 0));
        }
    }

    #[test]
    fn red_green_deficiency_profiles_do_not_use_red_or_green() {
        for palette in [&PROTANOPIA, &DEUTERANOPIA] {
            assert!(palette.styles.iter().all(|style| !matches!(
                style.foreground,
                Some(super::TerminalColor::Red | super::TerminalColor::Green)
            )));
        }
    }

    #[test]
    fn tritanopia_avoids_documented_confusion_hues() {
        assert!(TRITANOPIA.styles.iter().all(|style| !matches!(
            style.foreground,
            Some(
                super::TerminalColor::Blue
                    | super::TerminalColor::Green
                    | super::TerminalColor::Yellow
                    | super::TerminalColor::Magenta
            )
        )));
    }

    #[test]
    fn every_colored_status_has_a_non_color_attribute() {
        for profile in COLORED {
            let theme = Theme::for_profile(profile);
            for role in [Role::Success, Role::Failure, Role::Blocked, Role::Skipped] {
                assert_ne!(theme.palette.styles[role as usize].attributes, 0);
            }
        }
    }
}
