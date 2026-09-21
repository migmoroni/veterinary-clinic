use serde_json::{json, Value};
use std::{fs, path::Path};

pub fn base_config(program: impl AsRef<Path>) -> Value {
    json!({
        "schemaVersion":6,"workspaceRoot":".","defaultGroup":"all","outputLimitBytes":4096,
        "tools":[{"id":"fixture","program":program.as_ref(),"requiresTools":[],"versionArgs":["--version"],"versionParser":"firstSemver"}],
        "checks":[{"id":"fixture.check","label":"Fixture","description":"Runs the fixture.","toolId":"fixture","args":["run"],"requiresTools":[],"timeoutSeconds":5}],
        "suites":[{"id":"fixture","label":"Fixture","description":"All checks.","checks":[{"checkId":"fixture.check","dependsOn":[]}]}],
        "groups":[{"id":"all","label":"All","description":"All validation.","members":[{"kind":"suite","id":"fixture"}]}]
    })
}

pub fn write_config(root: &Path, value: &Value) -> std::path::PathBuf {
    let path = root.join("config.json");
    fs::write(&path, serde_json::to_vec(value).unwrap()).unwrap();
    path
}

#[cfg(unix)]
#[allow(dead_code)]
pub fn executable(path: &Path, contents: &str) {
    use std::os::unix::fs::PermissionsExt;
    fs::write(path, contents).unwrap();
    let mut p = fs::metadata(path).unwrap().permissions();
    p.set_mode(0o755);
    fs::set_permissions(path, p).unwrap();
}
