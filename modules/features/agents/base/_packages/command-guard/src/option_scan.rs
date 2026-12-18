use std::{
    collections::{BTreeMap, BTreeSet, VecDeque},
    ffi::{OsStr, OsString},
};

use lexopt::Arg;

use crate::{
    error::{GuardError, Result},
    policy::OptionSyntax,
    shell::Word,
};

#[derive(Debug, Default)]
pub struct ScanResult {
    pub present: BTreeSet<String>,
    pub dynamic_relevant: bool,
}

pub fn scan(
    words: &[Word],
    syntax: &OptionSyntax,
    attached_value_options: &BTreeSet<String>,
) -> Result<ScanResult> {
    scan_with_arities(words, syntax, attached_value_options, &BTreeMap::new())
}

pub fn scan_with_arities(
    words: &[Word],
    syntax: &OptionSyntax,
    attached_value_options: &BTreeSet<String>,
    known_arities: &BTreeMap<String, usize>,
) -> Result<ScanResult> {
    let mut boundaries = VecDeque::new();
    let static_values = words
        .iter()
        .filter_map(Word::static_value)
        .collect::<BTreeSet<_>>();
    let mut remaining_dynamic = BTreeMap::new();
    let args = words
        .iter()
        .enumerate()
        .map(|(index, word)| match word.static_value() {
            Some(value) => {
                if value == "--" {
                    boundaries.push_back(index);
                }
                OsString::from(value)
            }
            None => {
                let sentinel = unique_dynamic_sentinel(index, &static_values);
                remaining_dynamic.insert(sentinel.clone(), index);
                sentinel
            }
        })
        .collect::<Vec<_>>();

    let value_taking = syntax.value_taking.iter().collect::<BTreeSet<_>>();
    let optional_equals = syntax.optional_equals.iter().collect::<BTreeSet<_>>();
    let mut boundary_is_trustworthy = true;
    let mut present = BTreeSet::new();
    let mut parser = lexopt::Parser::from_args(args);

    while let Some(argument) = parser
        .next()
        .map_err(|error| GuardError::Options(error.to_string()))?
    {
        let (option, long) = match argument {
            Arg::Long(name) => (format!("--{name}"), true),
            Arg::Short(name) => (format!("-{name}"), false),
            Arg::Value(_) => continue,
        };
        let known_arity = known_arities.get(&option).copied();
        let required = value_taking.contains(&option);
        let optional = optional_equals.contains(&option);
        let attached = attached_value_options.contains(&option);
        boundary_is_trustworthy &= known_arity.is_some() || required || optional || attached;
        present.insert(option);

        let arity = known_arity.unwrap_or_default().max(usize::from(required));
        if arity > 0 {
            consume_values(
                &mut parser,
                arity,
                &mut remaining_dynamic,
                words,
                &mut boundaries,
            )?;
        } else if optional && let Some(value) = parser.optional_value() {
            record_consumed_dynamic(&value, &mut remaining_dynamic, words);
        } else if long && attached {
            // Short options can still be followed by other flags in a cluster.
            let _ = parser.optional_value();
        }
    }
    let boundary = boundary_is_trustworthy
        .then(|| boundaries.front().copied())
        .flatten();
    let dynamic_relevant = remaining_dynamic
        .values()
        .any(|index| boundary.is_none_or(|value| *index < value));
    Ok(ScanResult {
        present,
        dynamic_relevant,
    })
}

fn consume_values(
    parser: &mut lexopt::Parser,
    arity: usize,
    remaining_dynamic: &mut BTreeMap<OsString, usize>,
    words: &[Word],
    boundaries: &mut VecDeque<usize>,
) -> Result<()> {
    let attached = parser.optional_value();
    if let Some(value) = attached.as_ref() {
        record_consumed_dynamic(value, remaining_dynamic, words);
    }
    for _ in usize::from(attached.is_some())..arity {
        let value = parser
            .value()
            .map_err(|error| GuardError::Options(error.to_string()))?;
        record_consumed_dynamic(&value, remaining_dynamic, words);
        if value == "--" {
            let _ = boundaries.pop_front();
        }
    }
    Ok(())
}

fn unique_dynamic_sentinel(index: usize, static_values: &BTreeSet<&str>) -> OsString {
    let mut salt = 0_usize;
    loop {
        let candidate = format!("__AGENT_DYNAMIC_{index}_{salt}__");
        if !static_values.contains(candidate.as_str()) {
            return candidate.into();
        }
        salt += 1;
    }
}

fn record_consumed_dynamic(
    value: &OsStr,
    remaining_dynamic: &mut BTreeMap<OsString, usize>,
    words: &[Word],
) {
    if let Some(&index) = remaining_dynamic.get(value)
        && !words[index].may_split()
    {
        remaining_dynamic.remove(value);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shell::Word;

    fn word(value: &str) -> Word {
        Word::synthetic(value)
    }

    fn dynamic() -> Word {
        Word::dynamic_exactly_one()
    }

    fn fd_syntax() -> OptionSyntax {
        OptionSyntax {
            value_taking: vec!["-E".into(), "-C".into()],
            optional_equals: vec!["--hyperlink".into()],
        }
    }

    #[test]
    fn value_taking_short_option_consumes_cluster_remainder() {
        let result = scan(&[word("-HEx")], &fd_syntax(), &BTreeSet::new()).unwrap();
        assert!(result.present.contains("-E"));
        assert!(!result.present.contains("-x"));
    }

    #[test]
    fn later_short_option_remains_visible() {
        let result = scan(&[word("-HIx")], &fd_syntax(), &BTreeSet::new()).unwrap();
        assert!(result.present.contains("-x"));
    }

    #[test]
    fn double_dash_makes_dynamic_positional_irrelevant() {
        let result = scan(&[word("--"), dynamic()], &fd_syntax(), &BTreeSet::new()).unwrap();
        assert!(!result.dynamic_relevant);
    }

    #[test]
    fn consumed_dynamic_value_is_not_an_option() {
        let result = scan(&[word("-C"), dynamic()], &fd_syntax(), &BTreeSet::new()).unwrap();
        assert!(!result.dynamic_relevant);
    }

    #[test]
    fn grammar_arity_hides_option_shaped_values() {
        let syntax = OptionSyntax {
            value_taking: vec![],
            optional_equals: vec![],
        };
        let deny = BTreeSet::from(["--danger".to_owned()]);
        let arities = BTreeMap::from([("--argstr".to_owned(), 2)]);
        let result = scan_with_arities(
            &[word("--argstr"), word("name"), word("--danger")],
            &syntax,
            &deny,
            &arities,
        )
        .unwrap();
        assert!(!result.present.contains("--danger"));
    }

    #[test]
    fn grammar_values_do_not_create_false_double_dash_boundaries() {
        let syntax = OptionSyntax {
            value_taking: vec![],
            optional_equals: vec![],
        };
        let arities = BTreeMap::from([("--argstr".to_owned(), 2)]);
        let consumed = scan_with_arities(
            &[word("--argstr"), word("name"), word("--"), dynamic()],
            &syntax,
            &BTreeSet::new(),
            &arities,
        )
        .unwrap();
        assert!(consumed.dynamic_relevant);

        let later_boundary = scan_with_arities(
            &[word("--argstr=name"), word("--"), word("--"), dynamic()],
            &syntax,
            &BTreeSet::new(),
            &arities,
        )
        .unwrap();
        assert!(!later_boundary.dynamic_relevant);
    }

    #[test]
    fn unknown_options_make_double_dash_boundaries_untrustworthy() {
        let result = scan(
            &[word("--future"), word("value"), word("--"), dynamic()],
            &fd_syntax(),
            &BTreeSet::new(),
        )
        .unwrap();
        assert!(result.dynamic_relevant);
    }

    #[test]
    fn literal_sentinel_is_not_dynamic() {
        let result = scan(
            &[word("__AGENT_DYNAMIC_0__")],
            &fd_syntax(),
            &BTreeSet::new(),
        )
        .unwrap();
        assert!(!result.dynamic_relevant);
    }

    #[test]
    fn literal_value_cannot_consume_a_later_dynamic_word() {
        let result = scan(
            &[word("-C"), word("__AGENT_DYNAMIC_2_0__"), dynamic()],
            &fd_syntax(),
            &BTreeSet::new(),
        )
        .unwrap();
        assert!(result.dynamic_relevant);
    }

    #[test]
    fn consumed_expansion_may_still_produce_options() {
        let result = scan(
            &[word("-C"), Word::dynamic()],
            &fd_syntax(),
            &BTreeSet::new(),
        )
        .unwrap();
        assert!(result.dynamic_relevant);
    }

    #[test]
    fn denial_option_consumes_only_an_attached_value() {
        let deny = BTreeSet::from(["--exec".to_owned(), "-x".to_owned()]);
        let long = scan(&[word("--exec=echo")], &fd_syntax(), &deny).unwrap();
        let short = scan(&[word("-xecho")], &fd_syntax(), &deny).unwrap();
        assert!(long.present.contains("--exec"));
        assert!(short.present.contains("-x"));
        assert!(short.present.contains("-e"));
    }
}
