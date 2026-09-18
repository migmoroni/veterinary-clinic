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
`--color` selects the standard palette, while a named profile requires the
unambiguous `--color=<profile>` form. The same option is available to
`validate` and `check`. An explicit color option takes precedence over
`NO_COLOR`; without the option, output remains plain whether or not that
environment variable is defined. JSON and `--color` are intentionally
incompatible because the versioned document contains no presentation state.

## Groups, suites, and checks

Schema version 4 separates the three concepts:

- a group composes typed group and suite references in deterministic order;
- a suite executes one or more checks in one resolved working directory;
- a check describes one reusable command without knowing its suite or group.

```json
{
  "$schema": "../tools/workspace-validator/schemas/config.schema.json",
  "schemaVersion": 4,
  "workspaceRoot": "..",
  "defaultGroup": "all",
  "outputLimitBytes": 4096,
  "tools": [{
    "id": "rustc",
    "program": "rustc",
    "requiresTools": [],
    "versionArgs": ["--version"],
    "versionParser": "firstSemver"
  }],
  "checks": [{
    "id": "compile",
    "label": "Compile",
    "description": "Checks that Rust source compiles.",
    "toolId": "rustc",
    "args": ["--version"],
    "requiresTools": [],
    "dependsOn": [],
    "timeoutSeconds": 30
  }],
  "suites": [{
    "id": "rust.compile",
    "label": "Compile",
    "description": "Compiles Rust code.",
    "checks": ["compile"]
  }],
  "groups": [{
    "id": "all",
    "label": "All",
    "description": "Runs the complete validation.",
    "members": [{ "kind": "suite", "id": "rust.compile" }]
  }]
}
```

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

Color is supplementary: statuses (`PASS`, `FAIL`, `BLOCKED`, `SKIPPED`), node
types (`GROUP`, `SUITE`, `CHECK`, `TOOL`, `GATE`), hierarchy, paths and
diagnostic labels remain written in every profile.

Structural borders use the terminal's default foreground in ordinary profiles.
Profiles with a dedicated contrast requirement may override that semantic role;
`high-contrast`, for example, uses one continuous cyan border around both
execution and result output.

| Profile | Intended presentation |
| --- | --- |
| `standard` | Familiar terminal colors with textual labels |
| `high-contrast` | Strong weight and attributes without dim text |
| `protanopia` | Avoids red-green distinctions for reduced red perception |
| `deuteranopia` | Avoids red-green distinctions for reduced green perception |
| `tritanopia` | Avoids documented blue-green, purple-red and yellow-pink pairs |
| `achromatopsia` | Uses typographic attributes without chromatic hues |
| `low-vision` | Uses high-intensity, non-dim tokens sparingly |

These profiles are presentation aids, not medical certification or a guarantee
of contrast on every terminal. Terminal palettes, fonts and background colors
remain controlled by the user's environment; choose the profile that is most
readable there.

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
reports, `result/json` serializes the isolated versioned document, and `theme`
owns all semantic palettes. The private `format` module contains shared plain
text formatting. `cli` selects one theme instance and composes these lifecycle
stages with the public commands and read-only inspections.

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
