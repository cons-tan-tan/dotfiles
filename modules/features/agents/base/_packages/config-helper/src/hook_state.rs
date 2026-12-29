use std::path::Path;

use serde::Deserialize;
use serde_json::{Map, Value, json};

use crate::error::{AppError, Result};

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HooksListResponse {
    pub data: Vec<HooksListEntry>,
}

#[derive(Debug, Deserialize)]
pub struct HooksListEntry {
    pub hooks: Vec<HookMetadata>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HookMetadata {
    pub key: String,
    pub event_name: String,
    #[serde(default)]
    pub handler_type: Option<String>,
    #[serde(default)]
    pub matcher: Option<String>,
    #[serde(default)]
    pub command: Option<String>,
    #[serde(default)]
    pub timeout_sec: Option<u64>,
    #[serde(default)]
    pub enabled: Option<bool>,
    pub current_hash: String,
}

#[derive(Debug, Clone, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct HookSpec {
    pub event_name: String,
    pub handler_type: String,
    pub matcher: Option<String>,
    pub command: String,
    pub timeout_sec: u64,
}

pub fn validated_hook_source(path: &Path) -> Result<&str> {
    match path.to_str() {
        Some("") => Err(AppError::new(
            "agent-config-helper: hooks path must not be empty",
        )),
        Some(source) => Ok(source),
        None => Err(AppError::new(
            "agent-config-helper: hooks path is not valid UTF-8",
        )),
    }
}

pub fn build_payload_for_specs(
    hooks_list: &HooksListResponse,
    specs: &[HookSpec],
    hooks_json_path: &Path,
) -> Result<Value> {
    validate_specs(specs)?;
    let hooks_json_path = validated_hook_source(hooks_json_path)?;
    let mut state = Map::new();
    for spec in specs {
        let matching = hooks_list
            .data
            .iter()
            .flat_map(|entry| &entry.hooks)
            .filter(|hook| metadata_matches(hook, spec))
            .collect::<Vec<_>>();
        if matching.len() != 1 {
            return Err(AppError::new(format!(
                "agent-config-helper: expected exactly one {} hook from the managed manifest, found {}",
                spec.event_name,
                matching.len()
            )));
        }
        let hook = matching[0];
        let (_, state_event) = event_names(&spec.event_name)?;
        let suffix = validated_state_suffix_for_event(&hook.key, state_event)?;
        state.insert(
            format!("{hooks_json_path}:{suffix}"),
            json!({
                "trusted_hash": hook.current_hash,
                "enabled": true,
            }),
        );
    }
    if state.len() != specs.len() {
        return Err(AppError::new(
            "agent-config-helper: managed hook manifest produced duplicate trust-state keys",
        ));
    }
    Ok(json!({"hooks": {"state": Value::Object(state)}}))
}

fn metadata_matches(hook: &HookMetadata, spec: &HookSpec) -> bool {
    hook.event_name == spec.event_name
        && hook.handler_type.as_deref() == Some(spec.handler_type.as_str())
        && hook.matcher == spec.matcher
        && hook.command.as_deref() == Some(spec.command.as_str())
        && hook.timeout_sec == Some(spec.timeout_sec)
        && hook.enabled == Some(true)
        && !hook.current_hash.trim().is_empty()
}

pub fn validate_specs(specs: &[HookSpec]) -> Result<()> {
    if specs.is_empty() {
        return Err(AppError::new(
            "agent-config-helper: hook manifest must not be empty",
        ));
    }
    for (index, spec) in specs.iter().enumerate() {
        validate_spec(spec)?;
        if specs[..index].contains(spec) {
            return Err(AppError::new(
                "agent-config-helper: duplicate managed hook manifest entry",
            ));
        }
    }
    Ok(())
}

fn validate_spec(spec: &HookSpec) -> Result<()> {
    event_names(&spec.event_name)?;
    if spec.handler_type != "command" || spec.command.trim().is_empty() || spec.timeout_sec == 0 {
        return Err(AppError::new(format!(
            "agent-config-helper: invalid managed {} hook manifest entry",
            spec.event_name
        )));
    }
    Ok(())
}

// Manifest and app-server name, hooks.json name, trust-state key.
const EVENT_NAMES: &[(&str, &str, &str)] = &[
    ("sessionStart", "SessionStart", "session_start"),
    ("userPromptSubmit", "UserPromptSubmit", "user_prompt_submit"),
    ("preToolUse", "PreToolUse", "pre_tool_use"),
];

fn event_names(event_name: &str) -> Result<(&'static str, &'static str)> {
    for &(manifest, hooks, state) in EVENT_NAMES {
        if manifest == event_name {
            return Ok((hooks, state));
        }
    }
    Err(AppError::new(
        "agent-config-helper: unsupported managed hook event",
    ))
}

pub fn hooks_event_name(event_name: &str) -> Result<&'static str> {
    event_names(event_name).map(|(hooks, _)| hooks)
}

pub(crate) fn is_hooks_json_event(event: &str) -> bool {
    EVENT_NAMES.iter().any(|&(_, hooks, _)| hooks == event)
}

fn validated_state_suffix_for_event(key: &str, expected_event: &str) -> Result<String> {
    let mut parts = key.rsplitn(4, ':');
    let handler = parts.next();
    let group = parts.next();
    let event = parts.next();
    let source = parts.next();

    let valid_decimal =
        |value: &str| !value.is_empty() && value.as_bytes().iter().all(u8::is_ascii_digit);
    match (source, event, group, handler) {
        (Some(source), Some(event), Some(group), Some(handler))
            if !source.is_empty()
                && event == expected_event
                && valid_decimal(group)
                && valid_decimal(handler) =>
        {
            Ok(format!("{expected_event}:{group}:{handler}"))
        }
        _ => Err(AppError::new(format!(
            "agent-config-helper: unexpected Codex hook key: {key}"
        ))),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn spec(event: &str, matcher: Option<&str>, command: &str) -> HookSpec {
        HookSpec {
            event_name: event.to_owned(),
            handler_type: "command".to_owned(),
            matcher: matcher.map(str::to_owned),
            command: command.to_owned(),
            timeout_sec: 10,
        }
    }

    fn hook(spec: &HookSpec, key: &str) -> HookMetadata {
        HookMetadata {
            key: key.to_owned(),
            event_name: spec.event_name.clone(),
            handler_type: Some(spec.handler_type.clone()),
            matcher: spec.matcher.clone(),
            command: Some(spec.command.clone()),
            timeout_sec: Some(spec.timeout_sec),
            enabled: Some(true),
            current_hash: "sha256:from-codex".to_owned(),
        }
    }

    fn payload(specs: &[HookSpec], hooks: Vec<HookMetadata>) -> Result<Value> {
        let response = HooksListResponse {
            data: vec![HooksListEntry { hooks }],
        };
        build_payload_for_specs(&response, specs, Path::new("/home/me/.codex/hooks.json"))
    }

    #[test]
    fn keeps_the_event_and_indices_when_replacing_the_hook_source() {
        let specs = [
            spec("sessionStart", None, "herdr"),
            spec("preToolUse", Some("Bash"), "guard"),
            spec("userPromptSubmit", None, "submit"),
        ];
        let hooks = vec![
            hook(&specs[0], "plugin:name:path:session_start:10:2"),
            hook(&specs[1], "source:pre_tool_use:1:0"),
            hook(&specs[2], "source:user_prompt_submit:0:0"),
        ];
        let expected = json!({"trusted_hash": "sha256:from-codex", "enabled": true});
        assert_eq!(
            payload(&specs, hooks).unwrap(),
            json!({"hooks": {"state": {
                "/home/me/.codex/hooks.json:session_start:10:2": expected,
                "/home/me/.codex/hooks.json:pre_tool_use:1:0": expected,
                "/home/me/.codex/hooks.json:user_prompt_submit:0:0": expected,
            }}})
        );
        assert_eq!(
            hooks_event_name("userPromptSubmit").unwrap(),
            "UserPromptSubmit"
        );
    }

    #[test]
    fn rejects_each_manifest_mismatch_and_untrusted_hook() {
        let specs = [spec("preToolUse", Some("Bash"), "guard")];
        let valid = hook(&specs[0], "source:pre_tool_use:1:0");
        let assert_rejected = |change: fn(&mut HookMetadata)| {
            let mut hook = valid.clone();
            change(&mut hook);
            let error = payload(&specs, vec![hook]).unwrap_err();
            assert!(error.to_string().contains("found 0"), "{error}");
        };
        assert_rejected(|hook| hook.event_name = "sessionStart".to_owned());
        assert_rejected(|hook| hook.handler_type = None);
        assert_rejected(|hook| hook.matcher = None);
        assert_rejected(|hook| hook.command = Some("other".to_owned()));
        assert_rejected(|hook| hook.timeout_sec = Some(11));
        assert_rejected(|hook| hook.enabled = Some(false));
        assert_rejected(|hook| hook.current_hash.clear());

        let error = payload(&specs, vec![valid.clone(), valid]).unwrap_err();
        assert!(error.to_string().contains("found 2"), "{error}");
    }
}
