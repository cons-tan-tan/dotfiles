use std::env;
use std::ffi::OsString;
use std::io::{self, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;

use crate::cli::{self, Action, Options};
use crate::config::Config;
use crate::error::{AppError, Result};
use crate::{diff, filesystem, include, managed_block, privilege};

struct Change {
    current: Vec<u8>,
    desired: Vec<u8>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum RestartStyle {
    Macos,
    LinuxSystemd,
    LinuxOther,
    Other,
}

pub trait Runtime {
    fn needs_elevation(&mut self, target: &Path) -> Result<bool> {
        privilege::needs_elevation(target)
    }

    fn ensure_sudo(&mut self, path: &Path) -> Result<()> {
        privilege::ensure_executable(path)
    }

    fn current_executable(&mut self) -> io::Result<PathBuf>;

    /// A successful production call never returns because `exec` replaces this process.
    /// Test runtimes return the child status to model that replacement boundary.
    fn exec(&mut self, program: &Path, arguments: &[OsString]) -> io::Result<u8>;

    fn before_lock(&mut self) {}

    fn restart_style(&self) -> RestartStyle;
}

pub struct SystemRuntime;

impl Runtime for SystemRuntime {
    fn current_executable(&mut self) -> io::Result<PathBuf> {
        env::current_exe()
    }

    fn exec(&mut self, program: &Path, arguments: &[OsString]) -> io::Result<u8> {
        let error = Command::new(program).args(arguments).exec();
        Err(error)
    }

    fn restart_style(&self) -> RestartStyle {
        match env::consts::OS {
            "macos" => RestartStyle::Macos,
            "linux" if Path::new("/run/systemd/system").is_dir() => RestartStyle::LinuxSystemd,
            "linux" => RestartStyle::LinuxOther,
            _ => RestartStyle::Other,
        }
    }
}

pub fn run(
    config: &Config,
    arguments: &[OsString],
    stdout: &mut dyn Write,
    stderr: &mut dyn Write,
    runtime: &mut dyn Runtime,
) -> Result<u8> {
    match cli::parse(arguments) {
        Ok(Action::Run(options)) => execute(config, options, arguments, stdout, stderr, runtime),
        Ok(Action::Help) => {
            write_bytes(stdout, cli::USAGE.as_bytes(), "write usage")?;
            Ok(0)
        }
        Err(error) => {
            write_line(stderr, &error.to_string(), "write argument error")?;
            write_bytes(stderr, cli::USAGE.as_bytes(), "write usage")?;
            Ok(2)
        }
    }
}

pub fn execute(
    config: &Config,
    options: Options,
    original_arguments: &[OsString],
    stdout: &mut dyn Write,
    stderr: &mut dyn Write,
    runtime: &mut dyn Runtime,
) -> Result<u8> {
    let Some(change) = preflight(config)? else {
        return report_up_to_date(&config.target, stdout);
    };
    if options.check {
        write_line(
            stderr,
            &format!(
                "apply-nix-settings: {} is not up to date",
                config.target.display()
            ),
            "write check status",
        )?;
        print_diff(&change, &config.target, stdout)?;
        return Ok(1);
    }
    if options.dry_run {
        print_diff(&change, &config.target, stdout)?;
        return Ok(0);
    }
    drop(change);

    if runtime.needs_elevation(&config.target)? && !config.elevated {
        runtime.ensure_sudo(&config.sudo)?;
        return exec_sudo(config, original_arguments, runtime);
    }

    runtime.before_lock();
    let lock = filesystem::TargetLock::acquire(&config.target)?;
    let snippet = validated_snippet(config, lock.target())?;
    let Some(desired) = render_change(lock.target(), lock.current(), &snippet)? else {
        return report_up_to_date(&config.target, stdout);
    };
    lock.replace(&desired)?;
    write_line(
        stdout,
        &format!("apply-nix-settings: wrote {}", config.target.display()),
        "write status",
    )?;
    print_restart_guidance(stdout, runtime.restart_style())?;
    Ok(0)
}

fn preflight(config: &Config) -> Result<Option<Change>> {
    let snippet = validated_snippet(config, &config.target)?;
    let current = filesystem::read_target(&config.target)?;
    Ok(render_change(&config.target, &current, &snippet)?
        .map(|desired| Change { current, desired }))
}

fn validated_snippet(config: &Config, target: &Path) -> Result<Vec<u8>> {
    let snippet = filesystem::read_snippet(&config.snippet)?;
    if let Some(nix_conf) = &config.nix_conf {
        include::validate(nix_conf, target)?;
    }
    Ok(snippet)
}

fn render_change(target: &Path, current: &[u8], snippet: &[u8]) -> Result<Option<Vec<u8>>> {
    let desired = managed_block::render_desired(current, snippet).map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: malformed managed block in {}: {error}",
            target.display()
        ))
    })?;
    Ok((current != desired).then_some(desired))
}

fn report_up_to_date(target: &Path, stdout: &mut dyn Write) -> Result<u8> {
    write_line(
        stdout,
        &format!(
            "apply-nix-settings: {} is already up to date",
            target.display()
        ),
        "write status",
    )?;
    Ok(0)
}

fn print_diff(change: &Change, target: &Path, stdout: &mut dyn Write) -> Result<()> {
    let output = diff::unified(&change.current, &change.desired, target);
    write_bytes(stdout, output.as_bytes(), "write diff")
}

fn exec_sudo(
    config: &Config,
    original_arguments: &[OsString],
    runtime: &mut dyn Runtime,
) -> Result<u8> {
    let executable = runtime.current_executable().map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: cannot resolve current executable: {error}"
        ))
    })?;
    let mut arguments = config.sudo_assignments();
    arguments.push(executable.into_os_string());
    arguments.extend_from_slice(original_arguments);
    runtime.exec(&config.sudo, &arguments).map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: cannot execute {}: {error}",
            config.sudo.display()
        ))
    })
}

fn print_restart_guidance(stdout: &mut dyn Write, style: RestartStyle) -> Result<()> {
    write_line(
        stdout,
        "apply-nix-settings: restart the Nix daemon for changes to take effect",
        "write restart guidance",
    )?;
    match style {
        RestartStyle::Macos => write_line(
            stdout,
            "  sudo launchctl kickstart -k system/org.nixos.nix-daemon",
            "write restart guidance",
        ),
        RestartStyle::LinuxSystemd => write_line(
            stdout,
            "  sudo systemctl restart nix-daemon.service",
            "write restart guidance",
        ),
        RestartStyle::LinuxOther => write_line(
            stdout,
            "  restart the WSL distro, or restart nix-daemon using your distro's service manager",
            "write restart guidance",
        ),
        RestartStyle::Other => Ok(()),
    }
}

fn write_line(writer: &mut dyn Write, value: &str, operation: &str) -> Result<()> {
    writer
        .write_all(value.as_bytes())
        .and_then(|()| writer.write_all(b"\n"))
        .and_then(|()| writer.flush())
        .map_err(|error| AppError::new(format!("apply-nix-settings: cannot {operation}: {error}")))
}

fn write_bytes(writer: &mut dyn Write, value: &[u8], operation: &str) -> Result<()> {
    writer
        .write_all(value)
        .and_then(|()| writer.flush())
        .map_err(|error| AppError::new(format!("apply-nix-settings: cannot {operation}: {error}")))
}
