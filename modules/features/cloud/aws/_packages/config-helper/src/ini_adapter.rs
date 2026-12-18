use std::collections::{BTreeMap, BTreeSet};

use ini_edit::ast::{AstNode, Entry, File};
use ini_edit::editor::Editor;
use ini_edit::{ParseOptions, SyntaxKind, SyntaxNode, parse_with};

use crate::error::{AppError, Result};

const LOGIN_SESSION_KEY: &str = "login_session";

#[derive(Debug)]
struct EntryData {
    value: String,
    index: usize,
}

#[derive(Debug)]
struct SectionData {
    raw_name: String,
    entries: BTreeMap<String, EntryData>,
}

#[derive(Debug)]
struct Document {
    sections: BTreeMap<String, SectionData>,
    profiles: BTreeMap<String, String>,
}

fn parse_options() -> ParseOptions {
    ParseOptions {
        inline_comments: true,
        ..ParseOptions::default()
    }
}

fn parse_document(source: &str) -> Result<Document> {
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
    collect_entries(file.preamble_entries(), "preamble")?;
    let mut sections = BTreeMap::new();
    let mut profiles = BTreeMap::new();
    for section in file.sections() {
        let raw_name = section
            .name()
            .ok_or_else(|| AppError::new("aws-config-helper: section has no name"))?;
        validate_component("section name", &raw_name)?;
        if sections.contains_key(&raw_name) {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate section [{raw_name}]"
            )));
        }
        let data = SectionData {
            raw_name: raw_name.clone(),
            entries: collect_entries(section.entries(), &format!("section [{raw_name}]"))?,
        };
        if let Some(logical) = logical_profile(&raw_name)?
            && let Some(previous) = profiles.insert(logical.clone(), raw_name.clone())
        {
            return Err(AppError::new(format!(
                "aws-config-helper: sections [{previous}] and [{raw_name}] refer to the same profile {logical}"
            )));
        }
        sections.insert(raw_name, data);
    }
    Ok(Document { sections, profiles })
}

pub fn validate(source: &str) -> Result<()> {
    parse_document(source).map(|_| ())
}

fn collect_entries(
    entries: impl Iterator<Item = Entry>,
    location: &str,
) -> Result<BTreeMap<String, EntryData>> {
    let mut collected = BTreeMap::new();
    // The editor indexes all entries, including indented children.
    for (index, entry) in entries.enumerate() {
        if is_indented(&entry) {
            continue;
        }
        let key = entry.key().ok_or_else(|| {
            AppError::new(format!("aws-config-helper: missing key in {location}"))
        })?;
        let normalized = normalize_key(&key)?;
        let value = entry.value().ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: key {key} in {location} has no value"
            ))
        })?;
        if collected
            .insert(normalized, EntryData { value, index })
            .is_some()
        {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate top-level key {key} in {location}"
            )));
        }
    }
    Ok(collected)
}

fn is_indented(entry: &Entry) -> bool {
    entry
        .syntax()
        .first_token()
        .is_some_and(|token| token.kind() == SyntaxKind::WHITESPACE)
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

fn profile<'a>(document: &'a Document, logical: &str) -> Option<&'a SectionData> {
    let raw = document.profiles.get(logical)?;
    document.sections.get(raw)
}

pub fn reconcile(baseline: &str, current: &str, managed_sections: &[String]) -> Result<String> {
    let baseline_document = parse_document(baseline)?;
    let current_document = parse_document(current)?;
    let mut logical_profiles = BTreeSet::new();
    for raw_section in managed_sections {
        validate_component("managed section name", raw_section)?;
        let logical = logical_profile(raw_section)?.ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: managed section [{raw_section}] is not an AWS profile"
            ))
        })?;
        let Some(baseline_section) = profile(&baseline_document, &logical) else {
            return Err(AppError::new(format!(
                "aws-config-helper: managed profile {logical} is absent from the baseline"
            )));
        };
        if baseline_section.raw_name != *raw_section {
            return Err(AppError::new(format!(
                "aws-config-helper: managed section [{raw_section}] does not match the baseline"
            )));
        }
        if !logical_profiles.insert(logical.clone()) {
            return Err(AppError::new(format!(
                "aws-config-helper: duplicate managed profile {logical}"
            )));
        }
    }

    let mut output = baseline.to_string();
    for logical in logical_profiles {
        let Some(current_profile) = profile(&current_document, &logical) else {
            continue;
        };
        let Some(session) = current_profile.entries.get(LOGIN_SESSION_KEY) else {
            continue;
        };
        if session.value.is_empty() {
            continue;
        }
        let baseline_profile = profile(&baseline_document, &logical)
            .expect("managed profile was checked against the baseline");
        output = set_profile_value(
            &output,
            &logical,
            &baseline_profile.raw_name,
            LOGIN_SESSION_KEY,
            &session.value,
        )?;
    }
    Ok(output)
}

fn set_profile_value(
    source: &str,
    logical: &str,
    raw_section: &str,
    key: &str,
    value: &str,
) -> Result<String> {
    validate_component("section name", raw_section)?;
    validate_component("key", key)?;
    validate_component("value", value)?;
    let document = parse_document(source)?;
    if let Some(section) = profile(&document, logical) {
        if let Some(existing) = section.entries.get(&key.to_ascii_lowercase()) {
            if existing.value == value {
                return Ok(source.to_string());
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
            let output = editor.finish();
            verify_value(&output, logical, key, value)?;
            return Ok(output);
        }
        return insert_entry(source, &section.raw_name, logical, key, value);
    }
    append_section(source, raw_section, logical, key, value)
}

fn verify_value(source: &str, logical: &str, key: &str, value: &str) -> Result<()> {
    let document = parse_document(source)?;
    let actual = profile(&document, logical)
        .and_then(|section| section.entries.get(&key.to_ascii_lowercase()));
    if actual.is_none_or(|entry| entry.value != value) {
        return Err(AppError::new(
            "aws-config-helper: edited value did not round-trip through the INI parser",
        ));
    }
    Ok(())
}

fn insert_entry(
    source: &str,
    raw_section: &str,
    logical: &str,
    key: &str,
    value: &str,
) -> Result<String> {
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
    let mut insertion = String::new();
    if needs_newline {
        insertion.push_str(eol);
    }
    insertion.push_str(key);
    insertion.push_str(" = ");
    insertion.push_str(value);
    insertion.push_str(eol);
    let mut output = source.to_string();
    output.insert_str(offset, &insertion);
    verify_value(&output, logical, key, value)?;
    Ok(output)
}

fn append_section(
    source: &str,
    raw_section: &str,
    logical: &str,
    key: &str,
    value: &str,
) -> Result<String> {
    if logical_profile(raw_section)?.as_deref() != Some(logical) {
        return Err(AppError::new(format!(
            "aws-config-helper: section [{raw_section}] does not identify profile {logical}"
        )));
    }
    let parsed = parse_with(source, &parse_options());
    let root = parsed.syntax();
    let eol = preferred_eol(&root, &root);
    let separator = section_separator(&root, source, eol);
    let mut output = source.to_string();
    output.push_str(&separator);
    output.push('[');
    output.push_str(raw_section);
    output.push(']');
    output.push_str(eol);
    output.push_str(key);
    output.push_str(" = ");
    output.push_str(value);
    output.push_str(eol);
    verify_value(&output, logical, key, value)?;
    Ok(output)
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

fn section_separator(root: &SyntaxNode, source: &str, eol: &str) -> String {
    if source.is_empty() {
        return String::new();
    }
    let last_line = match root.last_child() {
        Some(node) if node.kind() == SyntaxKind::SECTION => node.last_child(),
        other => other,
    };
    let terminated = root
        .last_token()
        .is_some_and(|token| token.kind() == SyntaxKind::NEWLINE);
    let blank = last_line.is_some_and(|node| node.kind() == SyntaxKind::BLANK_LINE);
    match (blank, terminated) {
        (true, true) => String::new(),
        (true, false) | (false, true) => eol.to_string(),
        (false, false) => format!("{eol}{eol}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unchanged_documents_round_trip_all_newline_styles() {
        for source in [
            "[profile test]\nregion = one\n",
            "[profile test]\r\nregion = one\r\n",
            "[profile test]\rregion = one\r",
            "[profile test]\nregion = one",
        ] {
            let document = parse_document(source).unwrap();
            assert_eq!(
                profile(&document, "test").unwrap().entries["region"].value,
                "one"
            );
            assert_eq!(
                set_profile_value(source, "test", "profile test", "region", "one").unwrap(),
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
        let output = set_profile_value(
            source,
            "with space",
            "profile \"with space\"",
            LOGIN_SESSION_KEY,
            "new-session",
        )
        .unwrap();

        assert!(output.contains("  login_session = nested\r\n"));
        assert!(output.contains("login_session = new-session # note\r\n"));
        assert!(output.contains("region: old   ; keep\r\n"));
    }

    #[test]
    fn insertion_uses_the_section_newline_and_keeps_existing_bytes() {
        for (eol, terminated) in [("\n", true), ("\r\n", true), ("\r", true), ("\r\n", false)] {
            let source = if terminated {
                format!("[profile test]{eol}region = one{eol}")
            } else {
                format!("[profile test]{eol}region = one")
            };
            let output = set_profile_value(
                &source,
                "test",
                "profile test",
                LOGIN_SESSION_KEY,
                "session",
            )
            .unwrap();
            assert!(output.starts_with(&source));
            assert!(output.ends_with(&format!("{eol}login_session = session{eol}")));
        }
    }

    #[test]
    fn missing_section_uses_the_file_newline_and_a_single_blank_line() {
        for eol in ["\n", "\r\n", "\r"] {
            let source = format!("[profile first]{eol}region = one{eol}");
            let output = set_profile_value(
                &source,
                "second",
                "profile second",
                LOGIN_SESSION_KEY,
                "session",
            )
            .unwrap();
            assert_eq!(
                output,
                format!(
                    "[profile first]{eol}region = one{eol}{eol}[profile second]{eol}login_session = session{eol}"
                )
            );
        }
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
            let source = format!("{header}Region = one\nregion = two\n");
            let error = parse_document(&source).unwrap_err();
            assert_eq!(
                error.to_string(),
                format!("aws-config-helper: duplicate top-level key region in {location}")
            );
        }
    }

    #[test]
    fn reconcile_inserts_and_updates_sessions_in_separate_profiles() {
        let baseline = concat!(
            "[default]\nregion = one\n\n",
            "[profile dev]\ns3 =\n  login_session = nested\n",
            "LOGIN_SESSION = old # keep\n",
        );
        let current =
            "[default]\nlogin_session = first\n[profile \"dev\"]\nlogin_session = second\n";
        let managed = ["profile dev".to_string(), "default".to_string()];
        let output = reconcile(baseline, current, &managed).unwrap();
        assert_eq!(
            output,
            concat!(
                "[default]\nregion = one\nlogin_session = first\n\n",
                "[profile dev]\ns3 =\n  login_session = nested\n",
                "LOGIN_SESSION = second # keep\n",
            )
        );
        assert_eq!(reconcile(&output, current, &managed).unwrap(), output);
    }

    #[test]
    fn bom_and_inline_comment_are_preserved() {
        let source = "\u{FEFF}[profile test]\nregion = one ; keep\n";
        let output = set_profile_value(source, "test", "profile test", "region", "two").unwrap();
        assert_eq!(output, "\u{FEFF}[profile test]\nregion = two ; keep\n");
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
