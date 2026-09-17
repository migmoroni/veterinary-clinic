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

## Hierarchical suites

Schema version 2 has two exclusive suite forms. A leaf owns one or more checks;
a composite owns one or more child suites. References form an acyclic graph,
so a suite may be shared by several parents. Shared suites execute once per
validation and reuse their result. A check definition referenced by different
leaves executes independently in each leaf context.

```json
{
  "$schema": "../tools/workspace-validator/schemas/config.schema.json",
  "schemaVersion": 2,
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
      "workingDirectory": ".",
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

Only suites declare `workingDirectory`. An explicit value is relative to
`workspaceRoot`; otherwise it is inherited transitively. A root without a
declaration uses the workspace root. A shared suite inheriting different
directories must declare its own directory. Absolute paths, `..`, missing
directories, and symlinks escaping the workspace are rejected before preflight.
Direct check selection always uses the workspace root.

Suite levels are derived from descendants: leaves are level 0 and composites
are one plus their highest child level. Human terminals show one progress bar
per active suite path. JSON mode is silent and reports normalized suites,
contextual check results, portable structural paths, and `workspaceRoot: "."`.

## Repository and reports

An initially dirty Git tree is accepted. The optional provider fingerprints
every Git-visible path before and after execution. Its synthetic integrity
result is stored under `repository.integrity`, never as a declared check, and
contributes once to the overall summary.

`schema config` and `schema report` print the checked-in version 2 contracts.
Breaking changes require a new schema version.

| Code | Meaning |
| ---: | --- |
| 0 | all selected checks passed |
| 1 | at least one check or repository integrity failed |
| 2 | blocked or skipped, with no failure |
| 3 | invalid CLI usage or configuration |
| 4 | internal executor/report failure |
| 130 | interrupted by the user |
