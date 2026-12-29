use std::collections::{BTreeMap, BTreeSet};

use ini_edit::ast::{AstNode, Entry, File};
use ini_edit::editor::Editor;
use ini_edit::{ParseOptions, SyntaxKind, SyntaxNode, parse_with};

use crate::error::{AppError, Result};

const LOGIN_SESSION_KEY: &str = "login_session";

#[derive(Debug)]
struct LoginSession {
    value: String,
    index: usize,
}

#[derive(Debug)]
struct Profile {
    raw_name: String,
    login_session: Option<LoginSession>,
}

type Profiles = BTreeMap<String, Profile>;

fn parse_options() -> ParseOptions {
    ParseOptions {
        inline_comments: true,
        ..ParseOptions::default()
    }
}

fn parse_document(source: &str) -> Result<Profiles> {
    let options = parse_options();
    let parsed = parse_with(source, &options);
    if let Some(error) = parsed.errors().first() {
        let (line, column) = error.line_col(source);
        return Err(AppError::new(format!(
            "aws-config-helper: invalid AWS config at line {line}, column {column}: {}",
            error.message
        )));
    }
    let file = File::cast(parsed.syntax())
        .ok_or_else(|| AppError::new("aws-config-helper: parser did not return an INI file"))?;
    validate_entries(file.preamble_entries(), "preamble")?;
    let mut section_names = BTreeSet::new();
    let mut profiles = Profiles::new();
    for section in file.sections() {
        let raw_name = section
            .name()
            .ok_or_else(|| AppError::new("aws-config-helper: section has no name"))?;
        validate_component("section name", &raw_name)?;
        if !section_names.insert(raw_name.clone()) {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate section [{raw_name}]"
            )));
        }
        let login_session = validate_entries(section.entries(), &format!("section [{raw_name}]"))?;
        let Some(logical) = logical_profile(&raw_name)? else {
            continue;
        };
        if let Some(previous) = profiles.get(&logical) {
            return Err(AppError::new(format!(
                "aws-config-helper: sections [{}] and [{raw_name}] refer to the same profile {logical}",
                previous.raw_name
            )));
        }
        profiles.insert(
            logical,
            Profile {
                raw_name,
                login_session,
            },
        );
    }
    Ok(profiles)
}

pub fn validate(source: &str) -> Result<()> {
    parse_document(source).map(|_| ())
}

fn validate_entries(
    entries: impl Iterator<Item = Entry>,
    location: &str,
) -> Result<Option<LoginSession>> {
    let mut keys = BTreeSet::new();
    let mut login_session = None;
    let mut top_level_indent = None;
    // AWS treats rows deeper than the last option as continuations.
    // The editor still counts them when indexing entries.
    for (index, entry) in entries.enumerate() {
        let indent = indentation(&entry);
        if top_level_indent.is_some_and(|level| indent > level) {
            continue;
        }
        top_level_indent = Some(indent);
        let key = entry.key().ok_or_else(|| {
            AppError::new(format!("aws-config-helper: missing key in {location}"))
        })?;
        let normalized = normalize_key(&key)?;
        let value = entry.value().ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: key {key} in {location} has no value"
            ))
        })?;
        let is_login_session = normalized == LOGIN_SESSION_KEY;
        if !keys.insert(normalized) {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate top-level key {key} in {location}"
            )));
        }
        if is_login_session {
            login_session = Some(LoginSession { value, index });
        }
    }
    Ok(login_session)
}

fn indentation(entry: &Entry) -> usize {
    entry
        .syntax()
        .first_token()
        .filter(|token| token.kind() == SyntaxKind::WHITESPACE)
        .map_or(0, |token| token.text().len())
}

fn normalize_key(key: &str) -> Result<String> {
    validate_component("key", key)?;
    Ok(key.to_ascii_lowercase())
}

fn validate_component(kind: &str, value: &str) -> Result<()> {
    if value.is_empty()
        || value.contains(['\r', '\n', '\0'])
        || (kind == "section name" && value.contains(['[', ']']))
    {
        return Err(AppError::new(format!("aws-config-helper: invalid {kind}")));
    }
    Ok(())
}

fn logical_profile(raw_name: &str) -> Result<Option<String>> {
    if raw_name == "default" {
        return Ok(Some("default".to_string()));
    }
    let Some(rest) = raw_name.strip_prefix("profile ") else {
        return Ok(None);
    };
    let logical = if rest.starts_with('"') || rest.ends_with('"') {
        let Some(inner) = rest
            .strip_prefix('"')
            .and_then(|value| value.strip_suffix('"'))
        else {
            return Err(AppError::new(format!(
                "aws-config-helper: malformed quoted profile section [{raw_name}]"
            )));
        };
        if inner.contains('"') {
            return Err(AppError::new(format!(
                "aws-config-helper: malformed quoted profile section [{raw_name}]"
            )));
        }
        inner
    } else {
        rest
    };
    if logical.is_empty() {
        return Err(AppError::new(format!(
            "aws-config-helper: empty profile name in section [{raw_name}]"
        )));
    }
    validate_component("profile name", logical)?;
    Ok(Some(logical.to_string()))
}

pub fn reconcile(baseline: &str, current: &str, managed_sections: &[String]) -> Result<String> {
    let baseline_profiles = parse_document(baseline)?;
    let current_profiles = parse_document(current)?;
    let mut managed = BTreeMap::new();
    for raw_section in managed_sections {
        validate_component("managed section name", raw_section)?;
        let logical = logical_profile(raw_section)?.ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: managed section [{raw_section}] is not an AWS profile"
            ))
        })?;
        let Some(baseline_section) = baseline_profiles.get(&logical) else {
            return Err(AppError::new(format!(
                "aws-config-helper: managed profile {logical} is absent from the baseline"
            )));
        };
        if baseline_section.raw_name != *raw_section {
            return Err(AppError::new(format!(
                "aws-config-helper: managed section [{raw_section}] does not match the baseline"
            )));
        }
        if managed.insert(logical.clone(), baseline_section).is_some() {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate managed profile {logical}"
            )));
        }
    }

    let mut output = baseline.to_string();
    // Each section is edited at most once, so its baseline entry indices stay valid.
    for (logical, section) in managed {
        let session = current_profiles
            .get(&logical)
            .and_then(|profile| profile.login_session.as_ref());
        if let Some(session) = session
            && !session.value.is_empty()
        {
            set_login_session(&mut output, &logical, section, &session.value)?;
        }
    }
    Ok(output)
}

fn set_login_session(
    source: &mut String,
    logical: &str,
    section: &Profile,
    value: &str,
) -> Result<()> {
    validate_component("value", value)?;
    if let Some(existing) = &section.login_session {
        if existing.value == value {
            return Ok(());
        }
        let options = parse_options();
        let editor = Editor::with_parse_options(source, &options);
        let entries = editor.section(&section.raw_name).entries_mut();
        let entry = entries.get(existing.index).ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: entry position changed in section [{}]",
                section.raw_name
            ))
        })?;
        entry.set_value(value);
        *source = editor.finish();
    } else {
        insert_login_session(source, &section.raw_name, value)?;
    }

    let profiles = parse_document(source)?;
    let actual = profiles
        .get(logical)
        .and_then(|section| section.login_session.as_ref());
    if actual.is_none_or(|entry| entry.value != value) {
        return Err(AppError::new(
            "aws-config-helper: edited value did not round-trip through the INI parser",
        ));
    }
    Ok(())
}

fn insert_login_session(source: &mut String, raw_section: &str, value: &str) -> Result<()> {
    let parsed = parse_with(source, &parse_options());
    let root = parsed.syntax();
    let file = File::cast(root.clone())
        .ok_or_else(|| AppError::new("aws-config-helper: parser did not return an INI file"))?;
    let section = file
        .sections()
        .find(|section| section.name().as_deref() == Some(raw_section))
        .ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: section [{raw_section}] disappeared before insertion"
            ))
        })?;
    let content = section
        .syntax()
        .children()
        .filter(|node| {
            matches!(
                node.kind(),
                SyntaxKind::SECTION_HEADER | SyntaxKind::ENTRY | SyntaxKind::COMMENT_LINE
            )
        })
        .last()
        .ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: section [{raw_section}] has no header"
            ))
        })?;
    let offset = u32::from(content.text_range().end()) as usize;
    let needs_newline = content
        .last_token()
        .is_none_or(|token| token.kind() != SyntaxKind::NEWLINE);
    let eol = preferred_eol(section.syntax(), &root);
    let prefix = if needs_newline { eol } else { "" };
    source.insert_str(
        offset,
        &format!("{prefix}{LOGIN_SESSION_KEY} = {value}{eol}"),
    );
    Ok(())
}

fn preferred_eol(primary: &SyntaxNode, fallback: &SyntaxNode) -> &'static str {
    let newline = primary
        .descendants_with_tokens()
        .filter_map(|element| element.into_token())
        .find(|token| token.kind() == SyntaxKind::NEWLINE)
        .or_else(|| {
            fallback
                .descendants_with_tokens()
                .filter_map(|element| element.into_token())
                .find(|token| token.kind() == SyntaxKind::NEWLINE)
        });
    match newline.as_ref().map(|token| token.text()) {
        Some("\r\n") => "\r\n",
        Some("\r") => "\r",
        _ => "\n",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unchanged_documents_round_trip_all_newline_styles() {
        for source in [
            "[profile test]\nlogin_session = one\n",
            "[profile test]\r\nlogin_session = one\r\n",
            "[profile test]\rlogin_session = one\r",
            "[profile test]\nlogin_session = one",
        ] {
            assert_eq!(
                reconcile(source, source, &["profile test".into()]).unwrap(),
                source
            );
        }
    }

    #[test]
    fn existing_value_preserves_formatting_and_nested_keys() {
        let source = concat!(
            "[profile \"with space\"]\r\n",
            "region: old   ; keep\r\n",
            "s3 =\r\n",
            "  login_session = nested\r\n",
            "login_session = old-session # note\r\n",
        );
        let current = "[profile \"with space\"]\nlogin_session = new-session\n";
        let output = reconcile(source, current, &["profile \"with space\"".into()]).unwrap();

        assert_eq!(output, source.replace("old-session", "new-session"));
    }

    #[test]
    fn insertion_uses_the_section_newline_and_keeps_existing_bytes() {
        let current = "[profile test]\nlogin_session = session\n";
        for (eol, terminated) in [("\n", true), ("\r\n", true), ("\r", true), ("\r\n", false)] {
            let source = if terminated {
                format!("[profile test]{eol}region = one{eol}")
            } else {
                format!("[profile test]{eol}region = one")
            };
            let output = reconcile(&source, current, &["profile test".into()]).unwrap();
            assert_eq!(
                output,
                format!("[profile test]{eol}region = one{eol}login_session = session{eol}")
            );
        }
    }

    #[test]
    fn managed_profile_must_exist_in_the_baseline() {
        let baseline = "[profile first]\nregion = one\n";
        let current = "[profile second]\nlogin_session = session\n";
        let error = reconcile(baseline, current, &["profile second".into()]).unwrap_err();
        assert_eq!(
            error.to_string(),
            "aws-config-helper: managed profile second is absent from the baseline"
        );
    }

    #[test]
    fn duplicate_managed_profiles_are_rejected() {
        let managed = ["default".into(), "default".into()];
        let error = reconcile("[default]\n", "", &managed).unwrap_err();
        assert_eq!(
            error.to_string(),
            "aws-config-helper: duplicate managed profile default"
        );
    }

    #[test]
    fn duplicate_and_malformed_input_is_rejected_without_values_in_errors() {
        for source in [
            "[profile test]\nkey = secret\nkey = secret\n",
            "[profile test]\ninvalid\n",
            "[profile test]\nregion = one\n[profile \"test\"]\nregion = two\n",
        ] {
            let error = parse_document(source).unwrap_err().to_string();
            assert!(!error.contains("secret"));
        }
    }

    #[test]
    fn duplicate_keys_are_rejected_even_outside_profiles() {
        for (header, location) in [
            ("", "preamble"),
            ("[plugins]\n", "section [plugins]"),
            ("[profile dev]\n", "section [profile dev]"),
        ] {
            for indent in ["", "  "] {
                let source = format!("{header}{indent}Region = one\n{indent}region = two\n");
                let error = parse_document(&source).unwrap_err();
                assert_eq!(
                    error.to_string(),
                    format!("aws-config-helper: duplicate top-level key region in {location}")
                );
            }
        }
    }

    #[test]
    fn reconcile_inserts_and_updates_sessions_in_separate_profiles() {
        let baseline = concat!(
            "[profile unmanaged]\nlogin_session = keep\n\n",
            "[default]\nregion = one\n\n",
            "[profile dev]\n  s3 =\n    login_session = nested\n",
            "  LOGIN_SESSION = old # keep\n",
        );
        let current = concat!(
            "[default]\n\tlogin_session = first\n",
            "[profile \"dev\"]\n  region = two\n  s3 =\n",
            "      max_concurrent_requests = 3\n",
            "    login_session = child\n",
            "  login_session = second\n",
            "[profile unmanaged]\nlogin_session = ignore\n",
        );
        let managed = ["profile dev".to_string(), "default".to_string()];
        let output = reconcile(baseline, current, &managed).unwrap();
        assert_eq!(
            output,
            concat!(
                "[profile unmanaged]\nlogin_session = keep\n\n",
                "[default]\nregion = one\nlogin_session = first\n\n",
                "[profile dev]\n  s3 =\n    login_session = nested\n",
                "  LOGIN_SESSION = second # keep\n",
            )
        );
        assert_eq!(reconcile(&output, current, &managed).unwrap(), output);
    }

    #[test]
    fn bom_and_inline_comment_are_preserved() {
        let source = "\u{FEFF}[profile test]\nlogin_session = one ; keep\n";
        let current = "[profile test]\nlogin_session = two\n";
        let output = reconcile(source, current, &["profile test".into()]).unwrap();
        assert_eq!(
            output,
            "\u{FEFF}[profile test]\nlogin_session = two ; keep\n"
        );
    }

    #[test]
    fn reconcile_keeps_managed_sessions_and_removes_legacy_credentials_and_profiles() {
        let baseline = "[profile managed]\nregion = one\n";
        let current = concat!(
            "[profile managed]\n",
            "region = changed\n",
            "credential_process = command\n",
            "login_session = session\n",
            "\n",
            "[profile unknown]\n",
            "login_session = remove\n",
        );

        let output = reconcile(baseline, current, &["profile managed".to_string()]).unwrap();

        assert!(output.contains("region = one"));
        assert!(!output.contains("credential_process"));
        assert!(output.contains("login_session = session"));
        assert!(!output.contains("unknown"));
        assert!(!output.contains("changed"));
    }
}
