use std::collections::BTreeMap;

use crate::{
    error::{GuardError, Result},
    policy::{CommandGrammar, CommandGrammarStage, SelectorKind, UnknownBehavior},
    shell::Word,
};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Classification {
    NotApplicable,
    Terminal,
    Canonical {
        words: Vec<Option<String>>,
        selector_indices: Vec<usize>,
    },
}

struct StageMatch {
    token: String,
    index: usize,
}

enum TerminalScan {
    Absent,
    Safe,
    Ambiguous(String),
}

pub fn classify(
    executable: &str,
    words: &[Word],
    grammars: &BTreeMap<String, CommandGrammar>,
) -> Result<Classification> {
    Ok(classify_with_boundary(executable, words, grammars.get(executable))?.0)
}

/// The boundary is the index of the launcher's -c or --command in the original words.
pub(crate) fn classify_with_boundary(
    executable: &str,
    words: &[Word],
    grammar: Option<&CommandGrammar>,
) -> Result<(Classification, Option<usize>)> {
    let Some(grammar) = grammar else {
        return Ok((Classification::NotApplicable, None));
    };

    let mut path = Vec::new();
    let mut selector_indices = Vec::new();
    let mut word_index = 1;
    while let Some(stage) = grammar.stages.iter().find(|stage| stage.at == path) {
        let Some(matched) = scan_stage(&words[word_index..], grammar, stage)? else {
            break;
        };
        path.push(matched.token);
        let selector_index = word_index + matched.index;
        selector_indices.push(selector_index);
        word_index = selector_index + 1;
    }
    let boundary = match (
        executable,
        path.first().map(String::as_str),
        selector_indices.first(),
    ) {
        ("nix", Some("develop" | "shell"), Some(index)) => {
            nix_command_boundary(words, index + 1, grammar)?
        }
        _ => None,
    };
    let outer = &words[1..boundary.unwrap_or(words.len())];
    let terminal = scan_terminal_option(outer, grammar)?;
    if matches!(terminal, TerminalScan::Safe) {
        return Ok((Classification::Terminal, None));
    }
    if path.is_empty() {
        return Ok((Classification::NotApplicable, None));
    }
    if let TerminalScan::Ambiguous(reason) = terminal {
        return Err(GuardError::Policy(reason));
    }
    let canonical = Classification::Canonical {
        words: std::iter::once(executable.to_owned())
            .chain(path)
            .map(Some)
            .collect(),
        selector_indices,
    };
    Ok((canonical, boundary))
}

pub(crate) fn long_option(value: &str) -> Option<(&str, Option<&str>)> {
    value.starts_with("--").then(|| {
        value
            .split_once('=')
            .map_or((value, None), |(option, arg)| (option, Some(arg)))
    })
}

pub(crate) fn is_terminal_option(grammar: &CommandGrammar, option: &str) -> bool {
    grammar.terminal_options.iter().any(|known| known == option)
}

fn scan_terminal_option(words: &[Word], grammar: &CommandGrammar) -> Result<TerminalScan> {
    let mut index = 0;
    let mut ambiguity = None;
    while let Some(word) = words.get(index) {
        let Some(value) = word.static_value() else {
            ambiguity.get_or_insert_with(|| {
                "a terminal option follows a dynamic argument and cannot be safely classified"
                    .to_owned()
            });
            index += 1;
            continue;
        };
        if value == "--" {
            break;
        }
        if let Some((option, attached)) = long_option(value) {
            if is_terminal_option(grammar, option) {
                return Ok(ambiguity.map_or(TerminalScan::Safe, TerminalScan::Ambiguous));
            }
            if let Some(arity) = grammar.options.get(option).copied() {
                let Some(next) = consume_terminal_option_values(
                    words,
                    index,
                    arity,
                    attached.is_some(),
                    option,
                )?
                else {
                    return Ok(TerminalScan::Absent);
                };
                index = next;
                continue;
            }
            if is_option_selector(grammar, option) && attached.is_none() {
                index += 1;
                continue;
            }
            ambiguity.get_or_insert_with(|| {
                format!("a terminal option follows unknown option {option} and cannot be safely classified")
            });
            index += 1;
            continue;
        }
        if value.starts_with('-') && value.len() > 1 {
            let mut chars = value[1..].char_indices().peekable();
            let mut consumed_to = index + 1;
            while let Some((_offset, name)) = chars.next() {
                let option = format!("-{name}");
                if is_terminal_option(grammar, &option) {
                    return Ok(ambiguity.map_or(TerminalScan::Safe, TerminalScan::Ambiguous));
                }
                if let Some(arity) = grammar.options.get(&option).copied() {
                    if arity > 0 {
                        let attached = chars.peek().is_some();
                        let Some(next) =
                            consume_terminal_option_values(words, index, arity, attached, &option)?
                        else {
                            return Ok(TerminalScan::Absent);
                        };
                        consumed_to = next;
                        break;
                    }
                    continue;
                }
                if is_option_selector(grammar, &option) {
                    continue;
                }
                ambiguity.get_or_insert_with(|| {
                    format!(
                        "a terminal option follows unknown option {option} and cannot be safely classified"
                    )
                });
            }
            index = consumed_to;
            continue;
        }
        index += 1;
    }
    Ok(TerminalScan::Absent)
}

fn is_option_selector(grammar: &CommandGrammar, option: &str) -> bool {
    grammar
        .stages
        .iter()
        .any(|stage| stage.selector == SelectorKind::Option && stage.aliases.contains_key(option))
}

fn scan_stage(
    words: &[Word],
    grammar: &CommandGrammar,
    stage: &CommandGrammarStage,
) -> Result<Option<StageMatch>> {
    let mut index = 0;
    let mut option_selector = None;
    let mut deferred_unknown: Option<String> = None;
    while let Some(word) = words.get(index) {
        let Some(value) = word.static_value() else {
            if stage.selector == SelectorKind::Positional || option_selector.is_none() {
                return Err(GuardError::Policy(
                    "a command selector is dynamic and cannot be safely classified".to_owned(),
                ));
            }
            index += 1;
            continue;
        };
        if value == "--" {
            if stage.selector == SelectorKind::Option {
                break;
            }
            index += 1;
            continue;
        }
        let mut scan_option = |option: &str| -> Result<Option<usize>> {
            if stage.selector == SelectorKind::Option
                && let Some(token) = stage.aliases.get(option)
            {
                record_option_selector(&mut option_selector, token, index)?;
                return Ok(None);
            }
            if is_terminal_option(grammar, option) {
                return Ok(None);
            }
            if let Some(&arity) = grammar.options.get(option) {
                return Ok(Some(arity));
            }

            // An unknown flag can be unrelated to a guarded positional branch,
            // or a modifier of a known operation. Keep the first pending error.
            if stage.unknown_option == UnknownBehavior::Deny {
                let reason = format!("unknown option {option} before a guarded command selector");
                if stage.selector != SelectorKind::Positional
                    || stage.unknown_selector != UnknownBehavior::Ignore
                {
                    return Err(GuardError::Policy(reason));
                }
                deferred_unknown.get_or_insert(reason);
            } else if stage.selector == SelectorKind::Option
                && stage.unknown_selector == UnknownBehavior::Deny
            {
                deferred_unknown.get_or_insert_with(|| {
                    format!("unknown command selector option {option} at {:?}", stage.at)
                });
            }
            Ok(None)
        };

        if let Some((option, attached)) = long_option(value) {
            index = match scan_option(option)? {
                Some(arity) => {
                    consume_option_values(words, index, arity, attached.is_some(), option)?
                }
                None => index + 1,
            };
            continue;
        }
        if value.starts_with('-') && value.len() > 1 {
            let mut chars = value[1..].chars().peekable();
            let mut consumed_to = index + 1;
            while let Some(name) = chars.next() {
                let option = format!("-{name}");
                if let Some(arity) = scan_option(&option)?
                    && arity > 0
                {
                    consumed_to = consume_option_values(
                        words,
                        index,
                        arity,
                        chars.peek().is_some(),
                        &option,
                    )?;
                    break;
                }
            }
            index = consumed_to;
            continue;
        }

        if stage.selector == SelectorKind::Positional {
            if let Some(token) = stage.aliases.get(value) {
                if let Some(reason) = deferred_unknown {
                    return Err(GuardError::Policy(reason));
                }
                return Ok(Some(StageMatch {
                    token: token.clone(),
                    index,
                }));
            }
            if deferred_unknown.is_some() {
                index += 1;
                continue;
            }
            return match stage.unknown_selector {
                UnknownBehavior::Deny => Err(GuardError::Policy(format!(
                    "unknown command selector {value:?} at {:?}",
                    stage.at
                ))),
                UnknownBehavior::Ignore => Ok(None),
            };
        }
        index += 1;
    }

    if option_selector.is_none()
        && let Some(reason) = deferred_unknown
        && stage.selector == SelectorKind::Option
    {
        return Err(GuardError::Policy(reason));
    }
    Ok(option_selector)
}

fn record_option_selector(
    selected: &mut Option<StageMatch>,
    token: &str,
    index: usize,
) -> Result<()> {
    if selected.is_some() {
        return Err(GuardError::Policy(
            "multiple operation selectors were found in one guarded command".to_owned(),
        ));
    }
    *selected = Some(StageMatch {
        token: token.to_owned(),
        index,
    });
    Ok(())
}

pub(crate) fn skip_known_option(
    words: &[Word],
    option_index: usize,
    grammar: &CommandGrammar,
) -> Result<Option<usize>> {
    let value = words
        .get(option_index)
        .and_then(Word::static_value)
        .ok_or_else(|| GuardError::Policy("a command option is dynamic".to_owned()))?;
    if let Some((option, attached)) = long_option(value) {
        let Some(arity) = grammar.options.get(option).copied() else {
            return Ok(None);
        };
        return consume_option_values(words, option_index, arity, attached.is_some(), option)
            .map(Some);
    }
    if !value.starts_with('-') || value == "-" {
        return Ok(None);
    }

    let mut chars = value[1..].chars().peekable();
    while let Some(name) = chars.next() {
        let option = format!("-{name}");
        let Some(arity) = grammar.options.get(&option).copied() else {
            return Ok(None);
        };
        if arity > 0 {
            return consume_option_values(
                words,
                option_index,
                arity,
                chars.peek().is_some(),
                &option,
            )
            .map(Some);
        }
    }
    Ok(Some(option_index + 1))
}

fn nix_command_boundary(
    words: &[Word],
    mut index: usize,
    grammar: &CommandGrammar,
) -> Result<Option<usize>> {
    let context = "nix shell argument before --command";
    while let Some(word) = words.get(index) {
        let value = word
            .static_value()
            .ok_or_else(|| GuardError::Policy(format!("{context} follows a dynamic argument")))?;
        if matches!(value, "-c" | "--command") {
            return Ok(Some(index));
        }
        if is_terminal_option(grammar, value) {
            return Ok(None);
        }
        if let Some(next) = skip_known_option(words, index, grammar)? {
            index = next;
            continue;
        }
        if value.starts_with('-') {
            return Err(GuardError::Policy(format!(
                "unknown option {value} before {context}"
            )));
        }
        index += 1;
    }
    Ok(None)
}

fn consume_option_values(
    words: &[Word],
    option_index: usize,
    arity: usize,
    attached: bool,
    option: &str,
) -> Result<usize> {
    let next = option_values_end(option_index, arity, attached, option)?;
    if next > words.len() {
        return Err(GuardError::Policy(format!(
            "option {option} is missing {} value(s)",
            next - words.len()
        )));
    }
    reject_splitting_option_values(words, option_index, next, option)?;
    Ok(next)
}

fn consume_terminal_option_values(
    words: &[Word],
    option_index: usize,
    arity: usize,
    attached: bool,
    option: &str,
) -> Result<Option<usize>> {
    let next = option_values_end(option_index, arity, attached, option)?;
    if next > words.len() {
        return Ok(None);
    }
    reject_splitting_option_values(words, option_index, next, option)?;
    Ok(Some(next))
}

fn reject_splitting_option_values(
    words: &[Word],
    option_index: usize,
    next: usize,
    option: &str,
) -> Result<()> {
    if words[option_index + 1..next].iter().any(Word::may_split) {
        return Err(GuardError::Policy(format!(
            "option {option} has an unquoted dynamic value that may expand to multiple arguments"
        )));
    }
    Ok(())
}

fn option_values_end(
    option_index: usize,
    arity: usize,
    attached: bool,
    option: &str,
) -> Result<usize> {
    if attached && arity == 0 {
        return Err(GuardError::Policy(format!(
            "option {option} does not accept an attached value"
        )));
    }
    let remaining = arity.saturating_sub(usize::from(attached));
    Ok(option_index + 1 + remaining)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::policy::{CommandGrammarStage, SelectorKind, UnknownBehavior};

    fn positional_grammar() -> BTreeMap<String, CommandGrammar> {
        let grammar = CommandGrammar {
            executable_aliases: BTreeMap::new(),
            options: BTreeMap::from([
                ("--flag".into(), 0),
                ("--one".into(), 1),
                ("--output".into(), 1),
                ("--target".into(), 1),
                ("--two".into(), 2),
                ("-x".into(), 0),
            ]),
            terminal_options: vec!["--help".into()],
            stages: vec![
                CommandGrammarStage {
                    at: vec![],
                    selector: SelectorKind::Positional,
                    aliases: BTreeMap::from([("group".into(), "group".into())]),
                    unknown_option: UnknownBehavior::Deny,
                    unknown_selector: UnknownBehavior::Ignore,
                },
                CommandGrammarStage {
                    at: vec!["group".into()],
                    selector: SelectorKind::Positional,
                    aliases: BTreeMap::from([
                        ("mutate".into(), "mutate".into()),
                        ("read".into(), "read".into()),
                    ]),
                    unknown_option: UnknownBehavior::Deny,
                    unknown_selector: UnknownBehavior::Deny,
                },
            ],
        };
        BTreeMap::from([("tool".into(), grammar)])
    }

    fn option_grammar(
        unknown_option: UnknownBehavior,
        unknown_selector: UnknownBehavior,
    ) -> BTreeMap<String, CommandGrammar> {
        let grammar = CommandGrammar {
            executable_aliases: BTreeMap::new(),
            options: BTreeMap::new(),
            terminal_options: vec![],
            stages: vec![CommandGrammarStage {
                at: vec![],
                selector: SelectorKind::Option,
                aliases: BTreeMap::from([
                    ("--read".into(), "read".into()),
                    ("-r".into(), "read".into()),
                ]),
                unknown_option,
                unknown_selector,
            }],
        };
        BTreeMap::from([("legacy".into(), grammar)])
    }

    #[test]
    fn positional_stages_skip_options_by_arity() {
        let grammars = positional_grammar();
        for args in [
            vec!["tool", "--flag", "group", "mutate"],
            vec!["tool", "--two", "group", "mutate", "group", "mutate"],
            vec!["tool", "group", "--one=raw", "mutate"],
            vec!["tool", "-x", "group", "--target", "tmp", "mutate"],
        ] {
            let words = args.into_iter().map(Word::synthetic).collect::<Vec<_>>();
            assert!(matches!(
                classify("tool", &words, &grammars).unwrap(),
                Classification::Canonical { words, .. }
                    if words == [
                        Some("tool".into()),
                        Some("group".into()),
                        Some("mutate".into()),
                    ]
            ));
        }
    }

    #[test]
    fn terminal_options_do_not_match_when_consumed_as_values() {
        let grammars = positional_grammar();
        let terminal = ["tool", "group", "mutate", "--help"].map(Word::synthetic);
        assert_eq!(
            classify("tool", &terminal, &grammars).unwrap(),
            Classification::Terminal
        );

        let value = ["tool", "--two", "name", "--help", "group", "read"].map(Word::synthetic);
        assert!(matches!(
            classify("tool", &value, &grammars).unwrap(),
            Classification::Canonical { .. }
        ));

        let terminal_as_value =
            ["tool", "group", "mutate", "--output", "--help"].map(Word::synthetic);
        assert!(matches!(
            classify("tool", &terminal_as_value, &grammars).unwrap(),
            Classification::Canonical { .. }
        ));
    }

    #[test]
    fn ambiguous_terminal_options_fail_closed_on_guarded_branches() {
        let grammars = positional_grammar();
        let unknown_option =
            ["tool", "group", "mutate", "--future-output", "--help"].map(Word::synthetic);
        assert!(classify("tool", &unknown_option, &grammars).is_err());

        let parsed = crate::shell::parse(r#"tool group mutate target "$OPTION" --help"#).unwrap();
        assert!(classify("tool", &parsed.commands[0].words, &grammars).is_err());
    }

    #[test]
    fn dynamic_option_selector_is_rejected() {
        let grammars = option_grammar(UnknownBehavior::Deny, UnknownBehavior::Ignore);
        let parsed = crate::shell::parse(r#"legacy "$OPERATION" target"#).unwrap();
        assert_eq!(parsed.commands[0].words[1].static_value(), None);
        assert!(matches!(
            classify("legacy", &parsed.commands[0].words, &grammars),
            Err(GuardError::Policy(reason)) if reason.contains("selector is dynamic")
        ));
    }

    #[test]
    fn unknown_options_only_fail_a_relevant_positional_branch() {
        let grammars = positional_grammar();
        for option in ["--future-option", "-f"] {
            let unrelated = ["tool", option, "other"].map(Word::synthetic);
            assert_eq!(
                classify("tool", &unrelated, &grammars).unwrap(),
                Classification::NotApplicable
            );

            let guarded = ["tool", option, "group", "mutate"].map(Word::synthetic);
            assert!(matches!(
                classify("tool", &guarded, &grammars),
                Err(GuardError::Policy(reason)) if reason.contains(option)
            ));
        }
    }

    #[test]
    fn option_selectors_can_ignore_modifiers_but_reject_unknown_operations() {
        let grammars = option_grammar(UnknownBehavior::Ignore, UnknownBehavior::Deny);
        for (args, index) in [
            (["legacy", "--read", "--modifier", "path"], 1),
            (["legacy", "--modifier", "--read", "path"], 2),
            (["legacy", "-vr", "-q", "path"], 1),
        ] {
            let query = args.map(Word::synthetic);
            assert_eq!(
                classify("legacy", &query, &grammars).unwrap(),
                Classification::Canonical {
                    words: vec![Some("legacy".into()), Some("read".into())],
                    selector_indices: vec![index],
                }
            );
        }

        for option in ["--future-operation", "-f"] {
            let future = ["legacy", option, "path"].map(Word::synthetic);
            assert!(matches!(
                classify("legacy", &future, &grammars),
                Err(GuardError::Policy(reason)) if reason.contains(option)
            ));
        }
    }
}
