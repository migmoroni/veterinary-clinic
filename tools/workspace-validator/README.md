# Workspace Validator

`workspace-validator` is a synchronous Rust CLI for declarative validation
graphs. It validates the complete configuration before starting processes,
checks tool versions, executes commands without a shell, applies timeouts, and
emits human or versioned JSON reports. It never installs dependencies, fixes
files, starts servers, or cleans subprocess output.

## Commands

```sh
cargo run -p workspace-validator -- config validate
cargo run -p workspace-validator -- validate [group-or-suite]
cargo run -p workspace-validator -- validate fast --color
cargo run -p workspace-validator -- validate fast --color=deuteranopia
cargo run -p workspace-validator -- validate fast --presentation=low-vision
cargo run -p workspace-validator -- validate fast --color=deuteranopia --presentation=low-vision
cargo run -p workspace-validator -- check <check-id>
cargo run -p workspace-validator -- list --tree
cargo run -p workspace-validator -- explain group <group-id>
cargo run -p workspace-validator -- explain suite <suite-id>
cargo run -p workspace-validator -- explain check <check-id>
cargo run -p workspace-validator -- schema config
cargo run -p workspace-validator -- schema report
```

The CLI discovers `.validation/config.json` from the current directory upward;
`--config` selects it explicitly. `config validate`, `list`, and `explain` are
read-only inspections and do not run preflight, repository snapshots, or
checks. `validate` without an ID selects `defaultGroup`; an explicit ID may
select either a group or a suite. The `check` command selects a reusable check
directly at the workspace root.

Human output is plain by default and never enables styling from TTY detection.
Visual accessibility is composed from two independent axes: `--color` chooses
only a palette, while `--presentation=<mode>` chooses only layout and emphasis.
Both options are available to `validate` and `check` and may be combined.
`--color` without a value selects the standard palette; a named palette
requires the unambiguous `--color=<palette>` form. A presentation always
requires `=` and a value. Neither option changes report data.

`NO_COLOR` controls only the implicit chromatic choice. Without `--color`, the
palette remains plain whether or not `NO_COLOR` exists; an explicit `--color`
selects the requested palette even when `NO_COLOR` is set. Consequently,
`--presentation=low-vision` can provide expanded, non-chromatic output, while
`--color=deuteranopia --presentation=low-vision` combines that layout with a
specific palette. JSON is intentionally incompatible with either visual option
because the versioned document contains no theme or presentation state.

## Groups, suites, and checks

The normative ownership rules and extension criteria for the configuration
contract are documented in [`CONFIG_DESIGN.md`](CONFIG_DESIGN.md).

Schema version 6 separates the three concepts:

- a group composes typed group and suite references in deterministic order;
- a suite executes one or more contextual check invocations in one resolved
  working directory;
- a check describes one reusable base command without knowing its suite or
  group.

```json
{
  "$schema": "../tools/workspace-validator/schemas/config.schema.json",
  "schemaVersion": 6,
  "workspaceRoot": "..",
  "defaultGroup": "all",
  "outputLimitBytes": 4096,
  "tools": [{
    "id": "cargo",
    "program": "cargo",
    "requiresTools": [],
    "versionArgs": ["--version"],
    "versionParser": "firstSemver"
  }],
  "checks": [{
    "id": "rust.cargo.compile",
    "label": "Compile",
    "description": "Checks that Rust source compiles.",
    "toolId": "cargo",
    "args": ["check", "{target}"],
    "requiresTools": [],
    "timeoutSeconds": 30
  }],
  "suites": [{
    "id": "rust.compile",
    "label": "Compile",
    "description": "Compiles Rust code.",
    "checks": [{
      "checkId": "rust.cargo.compile",
      "parameters": {
        "target": ["--workspace", "--all-targets"]
      },
      "dependsOn": []
    }]
  }],
  "groups": [{
    "id": "all",
    "label": "All",
    "description": "Runs the complete validation.",
    "members": [{ "kind": "suite", "id": "rust.compile" }]
  }]
}
```

A check argument formed entirely as `{name}` is a structured placeholder. A
suite invocation binds placeholders through `parameters`: a string produces
one argument and an array produces zero or more arguments at that exact
position. Missing parameters produce no arguments. Partial, recursive, and
shell interpolation do not exist, and a supplied parameter that is not present
in the check's argument template invalidates the complete configuration.

`dependsOn` is suite-local and references an earlier `checkId` in that same
suite. A check may occur only once per suite, so `checkId` is also the invocation
identity. Direct `check <id>` execution omits every placeholder and runs the
resulting general command at the workspace root.

Only suites accept `workingDirectory`. An explicit directory resolves directly
against `workspaceRoot`; omission uses the workspace root. Absolute paths,
`..`, missing paths, files, and symlinks escaping the workspace are rejected
before preflight. A check used by multiple suites executes independently in
each suite context.

Group references form a DAG. Groups and suites shared through convergent paths
execute once and subsequent references reuse their results. Group levels are
derived for presentation: suites are level zero and a group is one plus the
highest level among its members. IDs may not collide between groups and suites,
so `validate <id>` remains unambiguous.

## Reporting lifecycle

Reporting has two explicit lifecycle stages. `reporting::execution` is the
interactive adapter for `execution::progress::ProgressReporter`: it observes
typed events from an active run and owns only transient terminal state.
`reporting::result` renders an immutable `ValidationReport` as human text or
versioned JSON after execution finishes. Pure text formatting shared by both
stages remains internal in `reporting::format`.

Human execution and result presentation label each semantic layer explicitly:

```text
TOOL   prerequisite
GROUP  ordered composition
SUITE  executable check unit
CHECK  concrete counted validation
GATE   counted repository integrity result
```

Human mode first leaves the completed `Workspace Validator · Execution` block
in terminal scrollback and then prints the detailed
`Workspace Validator · Result` block. JSON mode uses silent progress and emits
only the completed report. Version 4 reports keep
`groups`, `suites`, and `checks` in separate collections. Group and suite
summaries aggregate their unique descendant checks for diagnosis, while the
overall summary counts only concrete checks and the optional repository gate.
Portable paths use workspace-relative forms and `workspaceRoot: "."`.

Multiline `stdout` and `stderr` diagnostics render as nested blocks. Every
content line, including an empty one, retains the outer report border and an
inner guide; truncated streams identify themselves as tails. The JSON report
continues to preserve the captured stream values and truncation flags directly.

Color is supplementary: statuses (`PASS`, `FAIL`, `BLOCKED`, `SKIPPED`), node
types (`GROUP`, `SUITE`, `CHECK`, `TOOL`, `GATE`), hierarchy, paths and
diagnostic labels remain written in every profile.

Structural borders use the foreground defined by the active palette. The
`high-contrast` palette gives them its own high-visibility color, while a plain
palette keeps the terminal's default foreground.

| Palette | Color policy |
| --- | --- |
| `standard` | Familiar terminal colors with textual labels |
| `high-contrast` | Bright terminal colors and strongly differentiated structural borders |
| `protanopia` | Avoids red-green distinctions for reduced red perception |
| `deuteranopia` | Avoids red-green distinctions for reduced green perception |
| `tritanopia` | Avoids documented blue-green, purple-red and yellow-pink pairs |
| `achromatopsia` | Uses typographic attributes without chromatic hues |

| Presentation | Layout and emphasis policy |
| --- | --- |
| `standard` | Regular density, spacing and progress width |
| `low-vision` | Removes dim styling, widens progress, adds two lines between major sections and one line between individual entries |

Execution and result trees use the same explicit connectors for groups, suites,
and checks in every presentation. In `low-vision`, spacing inside those
hierarchies preserves their vertical connectors, so related nodes remain
visually continuous. Execution stages use the two-line section gap, while nodes
within a stage use the one-line item gap. In the result, every major division
receives the two-line section gap above and below, while individual entries
retain the one-line item gap. Human output always leaves one blank line between
the completed execution block and its detailed result.

For example:

```sh
workspace-validator validate fast --presentation=low-vision
workspace-validator validate fast --color=high-contrast --presentation=low-vision
workspace-validator validate fast --color=achromatopsia --presentation=low-vision
workspace-validator check rust.cargo.compile --color=protanopia --presentation=low-vision
```

These options are presentation aids, not medical certification or a guarantee
of contrast on every terminal. The application cannot change font family,
font size, zoom, DPI, background, or the terminal's configured color values.
Use the terminal's own font and zoom controls alongside the mode that is most
readable there. Color never carries exclusive meaning: statuses, node types,
hierarchy, paths, counts, and diagnostic labels remain explicit text.

An initially dirty Git tree is accepted. The optional repository provider
fingerprints every Git-visible path before and after execution. Its synthetic
result is stored under `repository.integrity` and contributes exactly once to
the overall summary.

## Source architecture

`contracts` owns versioned configuration and report documents. `config` loads
JSON, validates references and graphs, and resolves suite directories.
`planning` converts validated groups, suites, and checks into an immutable
plan. `execution/groups.rs` traverses groups iteratively,
`execution/suites.rs` executes suites, and `execution/checks.rs` owns concrete
check execution. `repository` captures Git state. Under `reporting`,
`execution` presents active progress, `result/human` renders themed completed
reports, and `result/json` serializes the isolated versioned document. The
private `theme/palette` module owns colors, `theme/presentation` owns metrics
and emphasis, `theme/style` owns deterministic merge primitives, and
`theme/mod` resolves one immutable combination for both human lifecycle stages.
The private `format` module contains shared plain text formatting. `cli` selects
the two independent axes and composes these lifecycle stages with the public
commands and read-only inspections.

The generic DAG operations, subprocess executor, and error type remain in
`dag.rs`, `process.rs`, and `error.rs`. Execution publishes typed group and
suite events through `execution::progress::ProgressReporter`; terminal
presentation implements that interface without controlling execution.

To add a check, suite, or group field, update `contracts/config.rs`, semantic
validation, planning, and the checked-in configuration schema. Report changes
start in `contracts/report.rs` and require regenerating the report schema. New
presentations consume contracts and progress events without starting processes
or querying the repository.

| Code | Meaning |
| ---: | --- |
| 0 | all selected checks passed |
| 1 | at least one check or repository integrity failed |
| 2 | blocked or skipped, with no failure |
| 3 | invalid CLI usage or configuration |
| 4 | internal executor/report failure |
| 130 | interrupted by the user |

## Outcome fixtures

The opt-in fixture workspace under [`fixtures/outcomes`](fixtures/outcomes)
exercises successful, failed, blocked, and skipped checks with real subprocess
execution and diagnostics. Its local `.validation/config.json` is discovered
only when validation starts inside that fixture tree or when `--config` names
it explicitly. Validation started elsewhere never traverses child directories
looking for additional configurations.

The fixture crates are also listed in the root Cargo workspace `exclude`
contract. Consequently, root checks using `--workspace` do not compile or run
the intentional failure. Their integration assertions use Rust's `#[ignore]`
and run only through the documented `--ignored` command. The validator has no
generic source ignore file:
source discovery belongs to each invoked tool, whose native include/exclude
rules remain authoritative. Explicit configuration selection and workspace
boundaries provide isolation without claiming to override Cargo, Svelte, Git,
or another check implementation.

See the [fixture README](fixtures/outcomes/README.md) for commands and expected
exit codes.
