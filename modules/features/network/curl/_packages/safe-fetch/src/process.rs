use std::env;
use std::ffi::OsString;
use std::io;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Command, ExitCode};

use crate::PolicyError;

pub fn run(
    name: &str,
    binary_env: &str,
    build_arguments: fn(Vec<OsString>) -> Result<Vec<OsString>, PolicyError>,
    policy_failure: ExitCode,
) -> ExitCode {
    let Some(child) = env::var_os(binary_env).filter(|value| !value.is_empty()) else {
        eprintln!("{name}: {binary_env} is not configured");
        return ExitCode::FAILURE;
    };
    let arguments = match build_arguments(env::args_os().skip(1).collect()) {
        Ok(arguments) => arguments,
        Err(error) => {
            eprintln!("{error}");
            return policy_failure;
        }
    };
    let child = Path::new(&child);
    let error = exec(child, &arguments);
    eprintln!("{name}: failed to execute {}: {error}", child.display());
    ExitCode::FAILURE
}

pub fn exec(program: &Path, arguments: &[OsString]) -> io::Error {
    Command::new(program).args(arguments).exec()
}
