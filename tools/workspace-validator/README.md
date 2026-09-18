# Workspace Validator

`workspace-validator` is a synchronous, reusable Rust CLI for declarative
validation DAGs. It validates the complete configuration before any process,
checks tool versions, executes checks without a shell, applies timeouts, and
emits human or versioned JSON reports. It never installs dependencies, fixes
files, starts servers, or cleans subprocess output.

## Commands

```sh
cargo run -p workspace-validator -- config validate
cargo run -p workspace-validator -- validate [suite]
cargo run -p workspace-validator -- check <check-id>
cargo run -p workspace-validator -- list --tree
cargo run -p workspace-validator -- explain suite <suite-id>
cargo run -p workspace-validator -- explain check <check-id>
cargo run -p workspace-validator -- schema config
cargo run -p workspace-validator -- schema report
```

The CLI discovers `.validation/config.json` from the current directory upward;
`--config` selects it explicitly. `config validate`, `list`, and `explain` do
not run preflight, repository snapshots, or checks.

`list --tree` projects the default suite and marks reused references.
`explain suite` shows every membership path from a graph root to the selected
suite, its reachable hierarchy, contextual commands, execution directories,
and required tools. Membership paths are reconstructed only for inspection;
normal validation plans visit each reachable suite once.

## Hierarchical suites

Schema version 3 has two exclusive suite forms. A leaf owns one or more checks;
a composite owns one or more child suites. References form an acyclic graph,
so a suite may be shared by several parents. Shared suites execute once per
validation and reuse their result. A check definition referenced by different
leaves executes independently in each leaf context.

```json
{
  "$schema": "../tools/workspace-validator/schemas/config.schema.json",
  "schemaVersion": 3,
  "workspaceRoot": "..",
  "defaultSuite": "all",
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
    "description": "Checks that the selected Rust source compiles.",
    "toolId": "rustc",
    "args": ["--version"],
    "requiresTools": [],
    "dependsOn": [],
    "timeoutSeconds": 30
  }],
  "suites": [
    {
      "id": "rust.compile",
      "label": "Compile",
      "description": "Compiles Rust code.",
      "checks": ["compile"]
    },
    {
      "id": "all",
      "label": "All",
      "description": "Runs the complete validation.",
      "suites": ["rust.compile"]
    }
  ]
}
```

Only leaf suites may declare `workingDirectory`. An explicit value is resolved
directly against `workspaceRoot`; a leaf without the field uses the workspace
root. Composite suites only organize references and never own or propagate an
execution directory. A shared leaf therefore has one stable directory and one
result regardless of the parent path used to reach it. Absolute paths, `..`,
missing paths, files, and symlinks escaping the workspace are rejected before
preflight. Direct check selection always uses the workspace root.

Suite levels are derived from descendants: leaves are level 0 and composites
are one plus their highest child level. Human terminals present active suite
paths as an indented tree. Only active work retains a progress bar; completed
nodes collapse into compact status, count, and duration lines. The final
execution tree remains in terminal scrollback as a closed run log. A detailed
result frame is then printed below it, nests checks beneath their owning leaf
suites, and labels every result layer as `TOOL`, `GROUP`, `SUITE`, `CHECK`, or
`GATE`. Its counted-outcomes section states how many concrete checks and
repository gates contribute to the final status. The explicit closing boundary
keeps consecutive runs distinct. JSON mode is silent and reports normalized
suites, contextual check results, relative leaf execution directories, and
`workspaceRoot: "."`. Leaf results include their effective relative
`workingDirectory`; composite results have no directory field.

## Repository and reports

An initially dirty Git tree is accepted. The optional provider fingerprints
every Git-visible path before and after execution. Its synthetic integrity
result is stored under `repository.integrity`, never as a declared check, and
contributes once to the overall summary.

`schema config` and `schema report` print the checked-in version 3 contracts.
Breaking changes require a new schema version.

## Source architecture

The crate follows a one-way dependency structure. `contracts` defines the
versioned configuration and report documents. `config` loads JSON, validates
the complete graph, and resolves leaf directories. `planning` converts a
validated configuration into an immutable execution plan. `repository`
captures and compares Git state, while `execution` owns preflight, checks,
suite traversal, cancellation, and final report assembly. `reporting` renders
results and implements terminal progress. `cli` is the top-level composition
layer and keeps read-only inspection commands in `cli/inspection.rs`.

The generic DAG operations, subprocess executor, and error type remain small
cross-cutting primitives in `dag.rs`, `process.rs`, and `error.rs`. Operational
modules depend on contracts, never the reverse. Execution emits progress only
through `execution::progress::ProgressReporter`; terminal presentation supplies
its implementation.

To add a check or suite, extend the versioned types in `contracts/config.rs`,
their semantic rules in `config`, and the immutable representation in
`planning` when needed. Runtime behavior belongs in `execution/checks.rs` or
`execution/suites.rs`. New report fields start in `contracts/report.rs` and
must be reflected by the checked-in schema. A new presentation consumes report
contracts from `contracts::report` and progress events from
`execution::progress`; its implementation belongs in `reporting` and does not
start processes or query the repository.

| Code | Meaning |
| ---: | --- |
| 0 | all selected checks passed |
| 1 | at least one check or repository integrity failed |
| 2 | blocked or skipped, with no failure |
| 3 | invalid CLI usage or configuration |
| 4 | internal executor/report failure |
| 130 | interrupted by the user |
