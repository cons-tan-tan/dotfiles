use std::ffi::{OsStr, OsString};
use std::path::PathBuf;

use crate::error::{AppError, Result};

#[derive(Debug, Eq, PartialEq)]
pub enum Command {
    Merge {
        source: PathBuf,
        payload: PathBuf,
        output: PathBuf,
    },
    GenerateManagedHookState {
        codex_bin: PathBuf,
        manifest: PathBuf,
        hooks_json_path: PathBuf,
        cwd: PathBuf,
    },
    ClaudeSelectIntegration {
        settings: PathBuf,
    },
    ClaudeRewriteSessionCommand {
        command: String,
        settings: PathBuf,
    },
    ClaudeMergeSettings {
        base: PathBuf,
        herdr: PathBuf,
    },
    CodexExtractHookState {
        config: PathBuf,
    },
    CodexRekeyHookState {
        hooks_path: PathBuf,
        state: PathBuf,
    },
    CodexApplyHookManifest {
        manifest: PathBuf,
        hooks: PathBuf,
    },
    CodexAppendCommandHook {
        event: String,
        matcher: Option<String>,
        command: String,
        timeout: u64,
        hooks: PathBuf,
    },
    CodexMergePayloads {
        base: PathBuf,
        herdr: PathBuf,
    },
}

#[derive(Debug, Eq, PartialEq)]
pub enum Action {
    Run(Command),
    Help,
}

pub const USAGE: &str = "\
Usage:
  agent-config-helper merge <source.toml> <payload.json> <output.toml>
  agent-config-helper generate-managed-hook-state \\
    --codex-bin <path> --manifest <json> --hooks-json-path <path> [--cwd <path>]
  agent-config-helper claude select-integration <settings.json>
  agent-config-helper claude rewrite-session-command --command <command> <settings.json>
  agent-config-helper claude merge-settings --base <json> --herdr <json>
  agent-config-helper codex extract-hook-state <config.toml>
  agent-config-helper codex rekey-hook-state --hooks-path <path> <state.json>
  agent-config-helper codex apply-hook-manifest --manifest <json> <hooks.json>
  agent-config-helper codex append-command-hook \
    --event <event> [--matcher <regex>] --command <command> --timeout <seconds> <hooks.json>
  agent-config-helper codex merge-payloads <base.json> <herdr.json>
";

pub fn parse(arguments: &[OsString]) -> Result<Action> {
    let Some(subcommand) = arguments.first() else {
        return Err(AppError::new(
            "agent-config-helper: a subcommand is required",
        ));
    };
    if is_help(subcommand) {
        return Ok(Action::Help);
    }
    match subcommand.to_str() {
        Some("merge") => parse_merge(&arguments[1..]),
        Some("generate-managed-hook-state") => parse_generate_hook_state(&arguments[1..]),
        Some("claude") => parse_claude(&arguments[1..]),
        Some("codex") => parse_codex(&arguments[1..]),
        _ => Err(AppError::new(format!(
            "agent-config-helper: unknown subcommand: {}",
            subcommand.to_string_lossy()
        ))),
    }
}

fn parse_merge(arguments: &[OsString]) -> Result<Action> {
    if arguments.iter().any(|argument| is_help(argument)) {
        return Ok(Action::Help);
    }
    let [source, payload, output] = arguments else {
        return Err(AppError::new(
            "agent-config-helper: merge requires source, payload, and output paths",
        ));
    };
    Ok(Action::Run(Command::Merge {
        source: source.into(),
        payload: payload.into(),
        output: output.into(),
    }))
}

fn parse_generate_hook_state(arguments: &[OsString]) -> Result<Action> {
    let mut codex_bin = None;
    let mut manifest = None;
    let mut hooks_json_path = None;
    let mut cwd = None;
    let mut args = arguments.iter();
    while let Some(option) = args.next() {
        if is_help(option) {
            return Ok(Action::Help);
        }
        let value = option_value(&mut args, option)?;
        match option.to_str() {
            Some("--codex-bin") => set_once(&mut codex_bin, PathBuf::from(value), option)?,
            Some("--manifest") => set_once(&mut manifest, PathBuf::from(value), option)?,
            Some("--hooks-json-path") => {
                set_once(&mut hooks_json_path, PathBuf::from(value), option)?;
            }
            Some("--cwd") => set_once(&mut cwd, PathBuf::from(value), option)?,
            _ => return Err(unknown_option(option)),
        }
    }
    Ok(Action::Run(Command::GenerateManagedHookState {
        codex_bin: required(codex_bin, "--codex-bin")?,
        manifest: required(manifest, "--manifest")?,
        hooks_json_path: required(hooks_json_path, "--hooks-json-path")?,
        cwd: cwd
            .map_or_else(std::env::current_dir, Ok)
            .map_err(|error| {
                AppError::new(format!(
                    "agent-config-helper: cannot resolve current directory: {error}"
                ))
            })?,
    }))
}

fn parse_claude(arguments: &[OsString]) -> Result<Action> {
    let Some(subcommand) = arguments.first() else {
        return Err(AppError::new(
            "agent-config-helper: a Claude subcommand is required",
        ));
    };
    if is_help(subcommand) {
        return Ok(Action::Help);
    }
    match subcommand.to_str() {
        Some("select-integration") => parse_claude_select_integration(&arguments[1..]),
        Some("rewrite-session-command") => parse_claude_rewrite_session_command(&arguments[1..]),
        Some("merge-settings") => parse_claude_merge_settings(&arguments[1..]),
        _ => Err(AppError::new(format!(
            "agent-config-helper: unknown Claude subcommand: {}",
            subcommand.to_string_lossy()
        ))),
    }
}

fn parse_claude_select_integration(arguments: &[OsString]) -> Result<Action> {
    if help_requested(arguments, &[]) {
        return Ok(Action::Help);
    }
    let settings = exactly_one_path(
        arguments,
        "claude select-integration requires a settings JSON path",
    )?;
    Ok(Action::Run(Command::ClaudeSelectIntegration { settings }))
}

fn parse_claude_rewrite_session_command(arguments: &[OsString]) -> Result<Action> {
    parse_option_and_path(
        arguments,
        "claude rewrite-session-command",
        "--command",
        "Claude settings JSON",
        |value| {
            value
                .to_str()
                .map(str::to_owned)
                .ok_or_else(|| AppError::new("agent-config-helper: command must be valid UTF-8"))
        },
        |command, settings| Command::ClaudeRewriteSessionCommand { command, settings },
    )
}

fn parse_claude_merge_settings(arguments: &[OsString]) -> Result<Action> {
    if help_requested(arguments, &["--base", "--herdr"]) {
        return Ok(Action::Help);
    }
    let mut base = None;
    let mut herdr = None;
    let mut args = arguments.iter();
    while let Some(option) = args.next() {
        let slot = match option.to_str() {
            Some("--base") => &mut base,
            Some("--herdr") => &mut herdr,
            _ => return Err(unknown_option(option)),
        };
        let value = option_value(&mut args, option)?;
        set_once(slot, PathBuf::from(value), option)?;
    }
    Ok(Action::Run(Command::ClaudeMergeSettings {
        base: required(base, "claude merge-settings: --base")?,
        herdr: required(herdr, "claude merge-settings: --herdr")?,
    }))
}

fn parse_codex(arguments: &[OsString]) -> Result<Action> {
    let Some(subcommand) = arguments.first() else {
        return Err(AppError::new(
            "agent-config-helper: a Codex subcommand is required",
        ));
    };
    if is_help(subcommand) {
        return Ok(Action::Help);
    }
    match subcommand.to_str() {
        Some("extract-hook-state") => parse_codex_extract_hook_state(&arguments[1..]),
        Some("rekey-hook-state") => parse_codex_rekey_hook_state(&arguments[1..]),
        Some("apply-hook-manifest") => parse_codex_apply_hook_manifest(&arguments[1..]),
        Some("append-command-hook") => parse_codex_append_command_hook(&arguments[1..]),
        Some("merge-payloads") => parse_codex_merge_payloads(&arguments[1..]),
        _ => Err(AppError::new(format!(
            "agent-config-helper: unknown Codex subcommand: {}",
            subcommand.to_string_lossy()
        ))),
    }
}

fn parse_codex_extract_hook_state(arguments: &[OsString]) -> Result<Action> {
    if help_requested(arguments, &[]) {
        return Ok(Action::Help);
    }
    let config = exactly_one_path(
        arguments,
        "codex extract-hook-state requires a config TOML path",
    )?;
    Ok(Action::Run(Command::CodexExtractHookState { config }))
}

fn parse_codex_rekey_hook_state(arguments: &[OsString]) -> Result<Action> {
    parse_option_and_path(
        arguments,
        "codex rekey-hook-state",
        "--hooks-path",
        "state JSON",
        |value| Ok(PathBuf::from(value)),
        |hooks_path, state| Command::CodexRekeyHookState { hooks_path, state },
    )
}

fn parse_codex_apply_hook_manifest(arguments: &[OsString]) -> Result<Action> {
    parse_option_and_path(
        arguments,
        "codex apply-hook-manifest",
        "--manifest",
        "hooks JSON",
        |value| Ok(PathBuf::from(value)),
        |manifest, hooks| Command::CodexApplyHookManifest { manifest, hooks },
    )
}

fn parse_codex_append_command_hook(arguments: &[OsString]) -> Result<Action> {
    const OPTIONS: &[&str] = &["--event", "--matcher", "--command", "--timeout"];
    if help_requested(arguments, OPTIONS) {
        return Ok(Action::Help);
    }
    let mut event = None;
    let mut matcher = None;
    let mut command = None;
    let mut timeout = None;
    let mut hooks = None;
    let mut args = arguments.iter();
    while let Some(argument) = args.next() {
        let mut text = || {
            option_value(&mut args, argument)?.to_str().ok_or_else(|| {
                AppError::new("agent-config-helper: hook metadata must be valid UTF-8")
            })
        };
        match argument.to_str() {
            Some("--event") => set_once(&mut event, text()?.to_owned(), argument)?,
            Some("--matcher") => set_once(&mut matcher, text()?.to_owned(), argument)?,
            Some("--command") => set_once(&mut command, text()?.to_owned(), argument)?,
            Some("--timeout") => {
                let seconds = text()?.parse::<u64>().map_err(|_| {
                    AppError::new("agent-config-helper: --timeout must be an integer")
                })?;
                set_once(&mut timeout, seconds, argument)?;
            }
            Some(value) if value.starts_with('-') => return Err(unknown_option(argument)),
            _ => set_path_once(&mut hooks, argument, "codex append-command-hook")?,
        }
    }
    Ok(Action::Run(Command::CodexAppendCommandHook {
        event: required(event, "--event")?,
        matcher,
        command: required(command, "--command")?,
        timeout: required(timeout, "--timeout")?,
        hooks: required_path(
            hooks,
            "codex append-command-hook requires a hooks JSON path",
        )?,
    }))
}

fn parse_codex_merge_payloads(arguments: &[OsString]) -> Result<Action> {
    if help_requested(arguments, &[]) {
        return Ok(Action::Help);
    }
    let [base, herdr] = arguments else {
        return Err(AppError::new(
            "agent-config-helper: codex merge-payloads requires base and Herdr JSON paths",
        ));
    };
    Ok(Action::Run(Command::CodexMergePayloads {
        base: base.into(),
        herdr: herdr.into(),
    }))
}

fn exactly_one_path(arguments: &[OsString], message: &str) -> Result<PathBuf> {
    let [path] = arguments else {
        return Err(AppError::new(format!("agent-config-helper: {message}")));
    };
    Ok(path.into())
}

fn parse_option_and_path<T>(
    arguments: &[OsString],
    command_name: &str,
    option_name: &str,
    path_name: &str,
    parse_value: impl Fn(&OsStr) -> Result<T>,
    command: impl FnOnce(T, PathBuf) -> Command,
) -> Result<Action> {
    if help_requested(arguments, &[option_name]) {
        return Ok(Action::Help);
    }
    let mut option = None;
    let mut path = None;
    let mut args = arguments.iter();
    while let Some(argument) = args.next() {
        if argument == option_name {
            let value = parse_value(option_value(&mut args, argument)?)?;
            set_once(&mut option, value, argument)?;
        } else if argument
            .to_str()
            .is_some_and(|value| value.starts_with('-'))
        {
            return Err(unknown_option(argument));
        } else {
            set_path_once(&mut path, argument, command_name)?;
        }
    }
    Ok(Action::Run(command(
        required(option, option_name)?,
        required_path(path, &format!("{command_name} requires a {path_name} path"))?,
    )))
}

fn option_value<'a>(
    arguments: &mut std::slice::Iter<'a, OsString>,
    option: &OsStr,
) -> Result<&'a OsStr> {
    arguments.next().map(OsString::as_os_str).ok_or_else(|| {
        AppError::new(format!(
            "agent-config-helper: {} requires a value",
            option.to_string_lossy()
        ))
    })
}

fn set_path_once(slot: &mut Option<PathBuf>, argument: &OsStr, command_name: &str) -> Result<()> {
    if slot.replace(PathBuf::from(argument)).is_some() {
        return Err(AppError::new(format!(
            "agent-config-helper: {command_name} received an unexpected argument: {}",
            argument.to_string_lossy()
        )));
    }
    Ok(())
}

fn required_path(value: Option<PathBuf>, message: &str) -> Result<PathBuf> {
    value.ok_or_else(|| AppError::new(format!("agent-config-helper: {message}")))
}

fn unknown_option(option: &OsStr) -> AppError {
    AppError::new(format!(
        "agent-config-helper: unknown option: {}",
        option.to_string_lossy()
    ))
}

fn is_help(argument: &OsStr) -> bool {
    argument == OsStr::new("-h") || argument == OsStr::new("--help")
}

fn help_requested(arguments: &[OsString], value_options: &[&str]) -> bool {
    let mut args = arguments.iter();
    while let Some(argument) = args.next() {
        if is_help(argument) {
            return true;
        }
        if argument
            .to_str()
            .is_some_and(|name| value_options.contains(&name))
        {
            args.next();
        }
    }
    false
}

fn set_once<T>(slot: &mut Option<T>, value: T, option: &OsStr) -> Result<()> {
    if slot.replace(value).is_some() {
        return Err(AppError::new(format!(
            "agent-config-helper: duplicate option: {}",
            option.to_string_lossy()
        )));
    }
    Ok(())
}

fn required<T>(value: Option<T>, option: &str) -> Result<T> {
    value.ok_or_else(|| AppError::new(format!("agent-config-helper: {option} is required")))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(arguments: &[&str]) -> Vec<OsString> {
        arguments.iter().map(OsString::from).collect()
    }

    #[test]
    fn parses_merge_paths() {
        assert_eq!(
            parse(&args(&["merge", "source", "payload", "output"])).unwrap(),
            Action::Run(Command::Merge {
                source: "source".into(),
                payload: "payload".into(),
                output: "output".into(),
            })
        );
    }

    #[test]
    fn parses_generate_options_in_any_order() {
        assert_eq!(
            parse(&args(&[
                "generate-managed-hook-state",
                "--manifest",
                "manifest.json",
                "--hooks-json-path",
                "/home/me/.codex/hooks.json",
                "--codex-bin",
                "/nix/store/codex",
                "--cwd",
                "/repo",
            ]))
            .unwrap(),
            Action::Run(Command::GenerateManagedHookState {
                codex_bin: "/nix/store/codex".into(),
                manifest: "manifest.json".into(),
                hooks_json_path: "/home/me/.codex/hooks.json".into(),
                cwd: "/repo".into(),
            })
        );
    }

    #[test]
    fn rejects_missing_duplicate_and_unknown_options() {
        assert!(parse(&args(&["generate-managed-hook-state"])).is_err());
        assert!(
            parse(&args(&[
                "generate-managed-hook-state",
                "--codex-bin",
                "/one",
                "--codex-bin",
                "/two",
            ]))
            .is_err()
        );
        assert!(
            parse(&args(&[
                "generate-managed-hook-state",
                "--unknown",
                "value"
            ]))
            .is_err()
        );
    }

    #[test]
    fn parses_all_claude_commands_and_named_options_in_any_order() {
        assert_eq!(
            parse(&args(&["claude", "select-integration", "settings.json"])).unwrap(),
            Action::Run(Command::ClaudeSelectIntegration {
                settings: "settings.json".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "claude",
                "rewrite-session-command",
                "settings.json",
                "--command",
                "herdr hook",
            ]))
            .unwrap(),
            Action::Run(Command::ClaudeRewriteSessionCommand {
                command: "herdr hook".to_owned(),
                settings: "settings.json".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "claude",
                "merge-settings",
                "--herdr",
                "herdr.json",
                "--base",
                "base.json",
            ]))
            .unwrap(),
            Action::Run(Command::ClaudeMergeSettings {
                base: "base.json".into(),
                herdr: "herdr.json".into(),
            })
        );
    }

    #[test]
    fn parses_all_codex_commands_and_named_options_in_any_order() {
        assert_eq!(
            parse(&args(&["codex", "extract-hook-state", "config.toml"])).unwrap(),
            Action::Run(Command::CodexExtractHookState {
                config: "config.toml".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "codex",
                "rekey-hook-state",
                "state.json",
                "--hooks-path",
                "/home/me/.codex/hooks.json",
            ]))
            .unwrap(),
            Action::Run(Command::CodexRekeyHookState {
                hooks_path: "/home/me/.codex/hooks.json".into(),
                state: "state.json".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "codex",
                "apply-hook-manifest",
                "hooks.json",
                "--manifest",
                "manifest.json",
            ]))
            .unwrap(),
            Action::Run(Command::CodexApplyHookManifest {
                manifest: "manifest.json".into(),
                hooks: "hooks.json".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "codex",
                "append-command-hook",
                "--timeout",
                "10",
                "--command",
                "guard",
                "hooks.json",
                "--event",
                "PreToolUse",
                "--matcher",
                "Bash",
            ]))
            .unwrap(),
            Action::Run(Command::CodexAppendCommandHook {
                event: "PreToolUse".to_owned(),
                matcher: Some("Bash".to_owned()),
                command: "guard".to_owned(),
                timeout: 10,
                hooks: "hooks.json".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "codex",
                "merge-payloads",
                "base.json",
                "herdr.json",
            ]))
            .unwrap(),
            Action::Run(Command::CodexMergePayloads {
                base: "base.json".into(),
                herdr: "herdr.json".into(),
            })
        );
    }

    #[test]
    fn new_commands_reject_missing_duplicate_unknown_and_extra_arguments() {
        for arguments in [
            &["claude", "select-integration"][..],
            &["claude", "rewrite-session-command", "--command", "hook"],
            &["claude", "merge-settings", "--base", "base"],
            &["codex", "extract-hook-state"],
            &["codex", "rekey-hook-state", "state"],
            &["codex", "apply-hook-manifest", "hooks"],
            &["codex", "merge-payloads", "base"],
        ] {
            assert!(parse(&args(arguments)).is_err(), "{arguments:?}");
        }

        for arguments in [
            &[
                "claude",
                "rewrite-session-command",
                "--command",
                "one",
                "--command",
                "two",
                "settings",
            ][..],
            &[
                "claude",
                "merge-settings",
                "--base",
                "one",
                "--base",
                "two",
                "--herdr",
                "herdr",
            ],
            &[
                "codex",
                "rekey-hook-state",
                "--hooks-path",
                "one",
                "--hooks-path",
                "two",
                "state",
            ],
        ] {
            assert!(parse(&args(arguments)).is_err(), "{arguments:?}");
        }

        for arguments in [
            &[
                "claude",
                "rewrite-session-command",
                "--unknown",
                "value",
                "settings",
            ][..],
            &[
                "claude",
                "merge-settings",
                "--base",
                "base",
                "--unknown",
                "value",
                "--herdr",
                "herdr",
            ],
            &["codex", "rekey-hook-state", "--unknown", "value", "state"],
            &[
                "codex",
                "apply-hook-manifest",
                "--unknown",
                "value",
                "hooks",
            ],
        ] {
            assert!(parse(&args(arguments)).is_err(), "{arguments:?}");
        }
        assert_eq!(
            parse(&args(&["claude", "merge-settings", "--unknown"]))
                .unwrap_err()
                .to_string(),
            "agent-config-helper: unknown option: --unknown"
        );

        assert!(
            parse(&args(&[
                "codex",
                "apply-hook-manifest",
                "--manifest",
                "manifest",
                "one",
                "two",
            ]))
            .is_err()
        );
    }

    #[cfg(unix)]
    #[test]
    fn command_requires_utf8_but_paths_remain_os_strings() {
        use std::os::unix::ffi::OsStringExt;

        let invalid = OsString::from_vec(vec![0xff]);
        let invalid_command = vec![
            OsString::from("codex"),
            OsString::from("append-command-hook"),
            OsString::from("--command"),
            invalid.clone(),
            OsString::from("--event"),
            OsString::from("SessionStart"),
            OsString::from("--timeout"),
            OsString::from("10"),
            OsString::from("hooks.json"),
        ];
        assert!(parse(&invalid_command).is_err());

        let invalid_path = vec![
            OsString::from("claude"),
            OsString::from("select-integration"),
            invalid.clone(),
        ];
        assert_eq!(
            parse(&invalid_path).unwrap(),
            Action::Run(Command::ClaudeSelectIntegration {
                settings: PathBuf::from(invalid),
            })
        );
    }

    #[test]
    fn a_help_flag_used_as_an_option_value_is_literal() {
        assert_eq!(
            parse(&args(&[
                "generate-managed-hook-state",
                "--manifest",
                "--help",
                "--codex-bin",
                "codex",
                "--hooks-json-path",
                "-h",
            ]))
            .unwrap(),
            Action::Run(Command::GenerateManagedHookState {
                codex_bin: "codex".into(),
                manifest: "--help".into(),
                hooks_json_path: "-h".into(),
                cwd: std::env::current_dir().unwrap(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "codex",
                "apply-hook-manifest",
                "hooks",
                "--manifest",
                "--help"
            ]))
            .unwrap(),
            Action::Run(Command::CodexApplyHookManifest {
                manifest: "--help".into(),
                hooks: "hooks".into(),
            })
        );
        assert_eq!(
            parse(&args(&[
                "claude",
                "rewrite-session-command",
                "--command",
                "-h",
                "settings"
            ]))
            .unwrap(),
            Action::Run(Command::ClaudeRewriteSessionCommand {
                command: "-h".into(),
                settings: "settings".into(),
            })
        );
    }

    #[test]
    fn help_succeeds_for_the_root_and_subcommands() {
        assert_eq!(parse(&args(&["--help"])).unwrap(), Action::Help);
        assert_eq!(parse(&args(&["merge", "--help"])).unwrap(), Action::Help);
        assert_eq!(
            parse(&args(&[
                "generate-managed-hook-state",
                "--cwd",
                "/repo",
                "--help"
            ]))
            .unwrap(),
            Action::Help
        );
        assert_eq!(parse(&args(&["claude", "--help"])).unwrap(), Action::Help);
        assert_eq!(
            parse(&args(&["codex", "merge-payloads", "--help"])).unwrap(),
            Action::Help
        );
        assert_eq!(
            parse(&args(&[
                "claude",
                "merge-settings",
                "--base",
                "base",
                "--help",
            ]))
            .unwrap(),
            Action::Help
        );
        assert!(parse(&args(&["claude", "bogus", "--help"])).is_err());
    }
}
