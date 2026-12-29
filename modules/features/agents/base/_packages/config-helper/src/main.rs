use std::env;
use std::ffi::OsString;
use std::fs;
use std::io::{self, Write};
use std::path::Path;
use std::process::ExitCode;

use agent_config_helper::app_server;
use agent_config_helper::cli::{self, Action, Command};
use agent_config_helper::error::{AppError, Result};
use agent_config_helper::{hook_state, merge, transforms};
use serde::de::DeserializeOwned;
use serde_json::Value;

fn main() -> ExitCode {
    match run_main() {
        Ok(code) => ExitCode::from(code),
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}

fn run_main() -> Result<u8> {
    let arguments: Vec<OsString> = env::args_os().skip(1).collect();
    let command = match cli::parse(&arguments) {
        Ok(Action::Run(command)) => command,
        Ok(Action::Help) => {
            print!("{}", cli::USAGE);
            return Ok(0);
        }
        Err(error) => {
            eprintln!("{error}");
            eprint!("{}", cli::USAGE);
            return Ok(2);
        }
    };
    let output = match command {
        Command::Merge {
            source,
            payload,
            output,
        } => {
            merge::merge(&source, &payload, &output)?;
            return Ok(0);
        }
        Command::GenerateManagedHookState {
            codex_bin,
            manifest,
            hooks_json_path,
            cwd,
        } => {
            let specs = read_hook_manifest(&manifest)?;
            let response = app_server::fetch_hooks_list(&codex_bin, &cwd)?;
            hook_state::build_payload_for_specs(&response, &specs, &hooks_json_path)
        }
        Command::ClaudeSelectIntegration { settings } => {
            let settings = read_json(&settings, "Claude settings")?;
            transforms::claude_select_integration(&settings)
        }
        Command::ClaudeRewriteSessionCommand { command, settings } => {
            let settings = read_json(&settings, "Claude settings")?;
            transforms::claude_rewrite_session_command(&settings, &command)
        }
        Command::ClaudeMergeSettings { base, herdr } => {
            let base = read_json(&base, "Claude base settings")?;
            let herdr = read_json(&herdr, "Claude Herdr settings")?;
            transforms::claude_merge_settings(&base, &herdr)
        }
        Command::CodexExtractHookState { config } => {
            let config = fs::read_to_string(&config)
                .map_err(|error| AppError::io("read Codex config TOML", &config, error))?;
            transforms::codex_extract_hook_state_from_toml(&config)
        }
        Command::CodexRekeyHookState { hooks_path, state } => {
            let state = read_json(&state, "Codex hook state")?;
            let hooks_path = hooks_path.to_str().ok_or_else(|| {
                AppError::new(format!(
                    "agent-config-helper: hooks path is not valid UTF-8: {}",
                    hooks_path.display()
                ))
            })?;
            transforms::codex_rekey_hook_state(&state, hooks_path)
        }
        Command::CodexApplyHookManifest { manifest, hooks } => {
            let specs = read_hook_manifest(&manifest)?;
            let hooks = read_json(&hooks, "Codex hooks")?;
            transforms::codex_apply_hook_manifest(&hooks, &specs)
        }
        Command::CodexAppendCommandHook {
            event,
            matcher,
            command,
            timeout,
            hooks,
        } => {
            let hooks = read_json(&hooks, "Codex hooks")?;
            transforms::codex_append_command_hook(
                &hooks,
                &event,
                matcher.as_deref(),
                &command,
                timeout,
            )
        }
        Command::CodexMergePayloads { base, herdr } => {
            let base = read_json(&base, "Codex base payload")?;
            let herdr = read_json(&herdr, "Codex Herdr payload")?;
            transforms::codex_merge_payloads(&base, &herdr)
        }
    }?;
    write_json(&output)?;
    Ok(0)
}

fn read_hook_manifest(path: &Path) -> Result<Vec<hook_state::HookSpec>> {
    let specs: Vec<_> = read_json(path, "managed hook manifest")?;
    hook_state::validate_specs(&specs)?;
    Ok(specs)
}

fn read_json<T: DeserializeOwned>(path: &Path, description: &str) -> Result<T> {
    let bytes = fs::read(path)
        .map_err(|error| AppError::io(&format!("read {description} JSON"), path, error))?;
    serde_json::from_slice(&bytes).map_err(|error| {
        // Serde data errors can include the offending value or an unknown field name.
        let detail = if error.is_data() {
            format!(
                "unexpected structure at line {} column {}",
                error.line(),
                error.column()
            )
        } else {
            error.to_string()
        };
        AppError::new(format!(
            "agent-config-helper: invalid {description} JSON in {}: {detail}",
            path.display()
        ))
    })
}

fn write_json(value: &Value) -> Result<()> {
    let stdout = io::stdout();
    let mut output = stdout.lock();
    serde_json::to_writer(&mut output, value).map_err(|error| {
        AppError::new(format!(
            "agent-config-helper: cannot write transformed JSON: {error}"
        ))
    })?;
    output.write_all(b"\n").map_err(|error| {
        AppError::new(format!(
            "agent-config-helper: cannot finish transformed JSON: {error}"
        ))
    })?;
    output.flush().map_err(|error| {
        AppError::new(format!(
            "agent-config-helper: cannot flush transformed JSON: {error}"
        ))
    })
}
