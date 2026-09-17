use crate::{error::ValidatorError, model::Config};
use std::{
    fs,
    path::{Path, PathBuf},
};

#[derive(Debug)]
pub struct ParsedConfig {
    pub config: Config,
    pub path: PathBuf,
}

pub fn discover(start: &Path) -> Result<PathBuf, ValidatorError> {
    let start = start
        .canonicalize()
        .map_err(|error| ValidatorError::Internal(error.to_string()))?;
    for directory in start.ancestors() {
        let candidate = directory.join(".validation/config.json");
        if candidate.exists() {
            return require_regular_file(&candidate);
        }
    }
    Err(ValidatorError::ConfigNotFound(start))
}

pub fn load(explicit: Option<&Path>, current: &Path) -> Result<ParsedConfig, ValidatorError> {
    let path = match explicit {
        Some(path) => require_regular_file(path)?,
        None => discover(current)?,
    };
    let contents = fs::read_to_string(&path).map_err(|source| ValidatorError::ConfigRead {
        path: path.clone(),
        source,
    })?;
    let config = serde_json::from_str(&contents)
        .map_err(|error| ValidatorError::invalid(&path, error.to_string()))?;
    Ok(ParsedConfig { config, path })
}

fn require_regular_file(path: &Path) -> Result<PathBuf, ValidatorError> {
    let metadata = fs::symlink_metadata(path).map_err(|source| ValidatorError::ConfigRead {
        path: path.to_path_buf(),
        source,
    })?;
    if !metadata.file_type().is_file() {
        return Err(ValidatorError::invalid(
            path,
            "configuration must be a regular file",
        ));
    }
    path.canonicalize()
        .map_err(|source| ValidatorError::ConfigRead {
            path: path.to_path_buf(),
            source,
        })
}
