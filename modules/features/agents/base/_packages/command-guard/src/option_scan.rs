use std::collections::{BTreeMap, BTreeSet};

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
    // lexopt sees one positional argument for each expansion. Use its remaining
    // argument count to look up the original words, even inside short flag clusters.
    let args = words
        .iter()
        .map(|word| word.static_value().unwrap_or_default());
    let mut parser = lexopt::Parser::from_args(args);
    let remaining_words = |parser: &mut lexopt::Parser| {
        let count = parser.try_raw_args()?.as_slice().len();
        Some(&words[words.len() - count..])
    };
    let option_error = |error: lexopt::Error| GuardError::Options(error.to_string());

    let value_taking = syntax.value_taking.iter().collect::<BTreeSet<_>>();
    let optional_equals = syntax.optional_equals.iter().collect::<BTreeSet<_>>();
    let mut boundary_is_trustworthy = true;
    let mut result = ScanResult::default();

    loop {
        if let Some([word, rest @ ..]) = remaining_words(&mut parser) {
            match word.static_value() {
                Some("--") => {
                    result.dynamic_relevant |= !boundary_is_trustworthy
                        && rest.iter().any(|word| word.static_value().is_none());
                    break;
                }
                None => result.dynamic_relevant = true,
                _ => {}
            }
        }
        let Some(argument) = parser.next().map_err(option_error)? else {
            break;
        };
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
        result.present.insert(option);

        let arity = known_arity.unwrap_or_default().max(usize::from(required));
        if arity > 0 {
            for _ in 0..arity {
                if let Some([word, ..]) = remaining_words(&mut parser) {
                    // A consumed expansion may still produce additional options.
                    result.dynamic_relevant |= word.static_value().is_none() && word.may_split();
                }
                parser.value().map_err(option_error)?;
            }
        } else if optional || (long && attached) {
            // Short options can still be followed by other flags in a cluster.
            let _ = parser.optional_value();
        }
    }
    Ok(result)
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
        for words in [
            vec![word("-C"), word("__AGENT_DYNAMIC_2_0__"), dynamic()],
            vec![word("-C__AGENT_DYNAMIC_1_0__"), dynamic()],
            vec![word("--hyperlink=__AGENT_DYNAMIC_1_0__"), dynamic()],
        ] {
            let result = scan(&words, &fd_syntax(), &BTreeSet::new()).unwrap();
            assert!(result.dynamic_relevant, "{words:?}");
        }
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
