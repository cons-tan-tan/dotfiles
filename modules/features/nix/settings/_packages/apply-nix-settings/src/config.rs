use std::env;
use std::ffi::OsString;
use std::path::{Path, PathBuf};

use crate::error::{AppError, Result};

const DEFAULT_TARGET: &str = "/etc/nix/nix.custom.conf";
const DEFAULT_NIX_CONF: &str = "/etc/nix/nix.conf";
const DEFAULT_SUDO: &str = "/usr/bin/sudo";

#[derive(Clone, Debug)]
pub struct Config {
    pub target: PathBuf,
    pub nix_conf: Option<PathBuf>,
    pub snippet: PathBuf,
    pub sudo: PathBuf,
    pub elevated: bool,
}

impl Config {
    pub fn from_environment() -> Result<Self> {
        let target = nonempty_environment("APPLY_NIX_SETTINGS_CONF")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(DEFAULT_TARGET));
        let nix_conf =
            resolve_nix_conf(&target, nonempty_environment("APPLY_NIX_SETTINGS_NIX_CONF"));
        let snippet = nonempty_environment("APPLY_NIX_SETTINGS_SNIPPET")
            .map(PathBuf::from)
            .ok_or_else(|| {
                AppError::new("apply-nix-settings: APPLY_NIX_SETTINGS_SNIPPET is required")
            })?;
        let sudo = nonempty_environment("APPLY_NIX_SETTINGS_SUDO")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(DEFAULT_SUDO));
        let elevated = env::var_os("APPLY_NIX_SETTINGS_ELEVATED").is_some_and(|value| value == "1");
        Ok(Self {
            target,
            nix_conf,
            snippet,
            sudo,
            elevated,
        })
    }

    pub fn sudo_assignments(&self) -> Vec<OsString> {
        let mut assignments = vec![
            assignment("APPLY_NIX_SETTINGS_ELEVATED", "1"),
            assignment("APPLY_NIX_SETTINGS_CONF", &self.target),
        ];
        if let Some(nix_conf) = &self.nix_conf {
            assignments.push(assignment("APPLY_NIX_SETTINGS_NIX_CONF", nix_conf));
        }
        assignments.extend([
            assignment("APPLY_NIX_SETTINGS_SNIPPET", &self.snippet),
            assignment("APPLY_NIX_SETTINGS_SUDO", &self.sudo),
        ]);
        assignments
    }
}

fn resolve_nix_conf(target: &Path, explicit: Option<OsString>) -> Option<PathBuf> {
    match explicit {
        Some(path) => Some(path.into()),
        None if target == Path::new(DEFAULT_TARGET) => Some(DEFAULT_NIX_CONF.into()),
        None => None,
    }
}

fn nonempty_environment(name: &str) -> Option<OsString> {
    env::var_os(name).filter(|value| !value.is_empty())
}

fn assignment(name: &str, value: impl AsRef<std::ffi::OsStr>) -> OsString {
    let mut assignment = OsString::from(name);
    assignment.push("=");
    assignment.push(value);
    assignment
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_target_requires_the_default_or_explicit_nix_conf() {
        let target = Path::new(DEFAULT_TARGET);
        assert_eq!(
            resolve_nix_conf(target, None),
            Some(DEFAULT_NIX_CONF.into())
        );
        assert_eq!(
            resolve_nix_conf(target, Some("alternate.conf".into())),
            Some("alternate.conf".into())
        );
    }
}
