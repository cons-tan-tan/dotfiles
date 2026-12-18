use std::ffi::{OsStr, OsString};
use std::os::unix::ffi::OsStrExt;

use crate::{
    PolicyError, contains, contains_ascii_case_insensitive, contains_control, find_flag,
    is_unsafe_header_name, split_long,
};

const LONG_NO_VALUE: &[&str] = &["--include", "--paginate", "--silent", "--slurp", "--help"];

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum ValueOption {
    Field,
    Header,
    Hostname,
    Jq,
    Preview,
    RawField,
    Template,
}

impl AsRef<str> for ValueOption {
    fn as_ref(&self) -> &str {
        match self {
            Self::Field => "--field",
            Self::Header => "--header",
            Self::Hostname => "--hostname",
            Self::Jq => "--jq",
            Self::Preview => "--preview",
            Self::RawField => "--raw-field",
            Self::Template => "--template",
        }
    }
}

const LONG_VALUE: &[ValueOption] = &[
    ValueOption::Field,
    ValueOption::Header,
    ValueOption::Hostname,
    ValueOption::Jq,
    ValueOption::Preview,
    ValueOption::RawField,
    ValueOption::Template,
];

const SHORT_NO_VALUE: &[u8] = b"i";
const SHORT_VALUE: &[(u8, ValueOption)] = &[
    (b'F', ValueOption::Field),
    (b'H', ValueOption::Header),
    (b'q', ValueOption::Jq),
    (b'p', ValueOption::Preview),
    (b'f', ValueOption::RawField),
    (b't', ValueOption::Template),
];

pub fn build_arguments(arguments: Vec<OsString>) -> Result<Vec<OsString>, PolicyError> {
    let mut pending: Option<ValueOption> = None;
    let mut endpoint_count = 0usize;
    let mut requested_help = false;
    for argument in &arguments {
        let bytes = argument.as_os_str().as_bytes();
        if let Some(option) = pending.take() {
            validate_value(option, bytes)?;
            continue;
        }
        if bytes == b"--" {
            return reject("--", "argument separators are not allowed");
        }
        if bytes.starts_with(b"--") {
            pending = parse_long(bytes)?;
            requested_help |= bytes == b"--help";
        } else if bytes.starts_with(b"-") {
            pending = parse_short(bytes)?;
        } else {
            validate_endpoint(bytes)?;
            endpoint_count += 1;
        }
    }
    if let Some(option) = pending {
        return Err(PolicyError::new(format!(
            "gh-api-get: '{}' requires a value",
            option.as_ref()
        )));
    }
    if endpoint_count != 1 && !(requested_help && endpoint_count == 0) {
        return Err(PolicyError::new(
            "gh-api-get: exactly one API endpoint is required",
        ));
    }

    let mut child = Vec::with_capacity(arguments.len() + 5);
    child.push(OsString::from("api"));
    // Pinning the host prevents ambient GH_HOST or gh config from redirecting
    // authenticated requests outside the trust boundary.
    child.push(OsString::from("--hostname"));
    child.push(OsString::from("github.com"));
    child.extend(arguments);
    child.push(OsString::from("--method"));
    child.push(OsString::from("GET"));
    Ok(child)
}

fn parse_long(argument: &[u8]) -> Result<Option<ValueOption>, PolicyError> {
    let (flag, value) = split_long(argument);
    if matches!(flag, b"--method" | b"--input") {
        return reject_lossy(
            flag,
            "it can change the request method or read a request body",
        );
    }
    if let Some(canonical) = find_flag(flag, LONG_NO_VALUE) {
        if value.is_some() {
            return reject(canonical, "this option does not accept a value");
        }
        return Ok(None);
    }
    if let Some(option) = find_flag(flag, LONG_VALUE) {
        if let Some(value) = value {
            validate_value(option, value)?;
            Ok(None)
        } else {
            Ok(Some(option))
        }
    } else {
        reject_lossy(flag, "it is not on the positive read-only allowlist")
    }
}

fn parse_short(argument: &[u8]) -> Result<Option<ValueOption>, PolicyError> {
    if argument.len() == 2 && SHORT_NO_VALUE.contains(&argument[1]) {
        return Ok(None);
    }
    if argument.starts_with(b"-X") {
        return reject("-X", "this wrapper always uses GET");
    }
    let Some((_, option)) = argument.get(1).and_then(|character| {
        SHORT_VALUE
            .iter()
            .find(|(candidate, _)| candidate == character)
    }) else {
        return reject_lossy(argument, "it is not on the positive read-only allowlist");
    };
    let value = &argument[2..];
    if value.is_empty() {
        Ok(Some(*option))
    } else {
        validate_value(*option, value)?;
        Ok(None)
    }
}

fn validate_value(option: ValueOption, value: &[u8]) -> Result<(), PolicyError> {
    let name = option.as_ref();
    if matches!(option, ValueOption::Field | ValueOption::RawField) {
        let Some(equals) = value.iter().position(|byte| *byte == b'=') else {
            return reject(name, "fields must use key=value syntax");
        };
        if equals == 0 {
            return reject(name, "field keys must not be empty");
        }
        let field = &value[equals + 1..];
        if field.starts_with(b"@") {
            return reject(
                name,
                "field values must not read local files or standard input",
            );
        }
        if contains_repository_placeholder(field) {
            return reject(
                name,
                "field values must be literal and must not expand local repository metadata",
            );
        }
    }
    if option == ValueOption::Header {
        validate_header(name, value)?;
    }
    if option == ValueOption::Jq && contains_ascii_case_insensitive(value, b"env") {
        return reject(
            name,
            "jq environment access is not allowed by the response-only policy",
        );
    }
    if option == ValueOption::Hostname && !value.eq_ignore_ascii_case(b"github.com") {
        return reject(
            name,
            "only github.com is trusted by the automatically allowed wrapper",
        );
    }
    Ok(())
}

fn contains_repository_placeholder(value: &[u8]) -> bool {
    [b"{owner}".as_slice(), b"{repo}", b"{branch}"]
        .iter()
        .any(|placeholder| contains(value, placeholder))
}

fn validate_endpoint(value: &[u8]) -> Result<(), PolicyError> {
    let has_scheme = value
        .iter()
        .position(|byte| *byte == b':')
        .is_some_and(|colon| {
            colon > 0
                && value[0].is_ascii_alphabetic()
                && value[1..colon]
                    .iter()
                    .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'+' | b'-' | b'.'))
        });
    if value.is_empty() || value.starts_with(b"//") || has_scheme {
        return reject(
            "endpoint",
            "absolute and scheme-relative URLs are not allowed; use a relative GitHub API endpoint",
        );
    }
    if contains_repository_placeholder(value) {
        return reject(
            "endpoint",
            "endpoints must be literal and must not expand local repository metadata",
        );
    }
    Ok(())
}

fn validate_header(option: &str, value: &[u8]) -> Result<(), PolicyError> {
    if contains_control(value) {
        return reject(
            option,
            "control characters can inject or reframe HTTP headers",
        );
    }
    let name = value.split(|byte| *byte == b':').next().unwrap_or_default();
    if is_unsafe_header_name(name) {
        return reject(
            option,
            "method override, pseudo, routing, and framing headers are not allowed",
        );
    }
    Ok(())
}

fn reject_lossy<T>(option: &[u8], reason: &str) -> Result<T, PolicyError> {
    reject(&OsStr::from_bytes(option).to_string_lossy(), reason)
}

fn reject<T>(option: &str, reason: &str) -> Result<T, PolicyError> {
    Err(PolicyError::new(format!(
        "gh-api-get: '{option}' is not allowed: {reason}"
    )))
}

#[cfg(test)]
mod tests {
    use super::*;
    use proptest::prelude::*;
    use std::os::unix::ffi::OsStringExt;

    fn args(values: &[&str]) -> Vec<OsString> {
        values.iter().map(OsString::from).collect()
    }

    fn assert_allowed(values: &[&str]) {
        assert!(
            build_arguments(args(values)).is_ok(),
            "expected arguments to be allowed: {values:?}"
        );
    }

    fn assert_denied(values: &[&str]) {
        assert!(
            build_arguments(args(values)).is_err(),
            "expected arguments to be denied: {values:?}"
        );
    }

    #[test]
    fn long_no_value_inventory_is_complete_and_allowed() {
        let cases = ["--include", "--paginate", "--silent", "--slurp", "--help"];

        assert_eq!(cases.as_slice(), LONG_NO_VALUE);
        for option in cases {
            let endpoint = if option == "--help" {
                Vec::new()
            } else {
                vec!["repos/o/r"]
            };
            let mut values = endpoint;
            values.push(option);
            assert_allowed(&values);
            assert_denied(&["repos/o/r", &format!("{option}=true")]);
        }
    }

    #[test]
    fn long_value_inventory_is_complete_and_classified() {
        let field_values = [("--field", "state=open"), ("--raw-field", "per_page=10")];
        let header_values = [("--header", "Accept: application/vnd.github+json")];
        let host_values = [("--hostname", "github.com")];
        let response_values = [
            ("--jq", ".id"),
            ("--preview", "nebula"),
            ("--template", "{{.id}}"),
        ];
        let classified = field_values
            .iter()
            .chain(&header_values)
            .chain(&host_values)
            .chain(&response_values)
            .map(|(name, _)| *name)
            .collect::<Vec<_>>();
        let mut inventory = LONG_VALUE.iter().map(AsRef::as_ref).collect::<Vec<_>>();
        let mut classified_sorted = classified;
        inventory.sort_unstable();
        classified_sorted.sort_unstable();

        assert_eq!(classified_sorted, inventory);
        for (option, value) in field_values
            .iter()
            .chain(&header_values)
            .chain(&host_values)
            .chain(&response_values)
        {
            assert_allowed(&["repos/o/r", option, value]);
            assert_allowed(&["repos/o/r", &format!("{option}={value}")]);
            assert_denied(&["repos/o/r", option]);
        }
    }

    #[test]
    fn short_option_inventory_is_classified() {
        assert_eq!(SHORT_NO_VALUE, b"i");
        assert_eq!(
            SHORT_VALUE,
            &[
                (b'F', ValueOption::Field),
                (b'H', ValueOption::Header),
                (b'q', ValueOption::Jq),
                (b'p', ValueOption::Preview),
                (b'f', ValueOption::RawField),
                (b't', ValueOption::Template),
            ]
        );
        assert_allowed(&["repos/o/r", "-i"]);
        for (option, attached, value) in [
            ("-F", "-Fstate=open", "state=open"),
            ("-f", "-fper_page=10", "per_page=10"),
            (
                "-H",
                "-HAccept: application/json",
                "Accept: application/json",
            ),
            ("-q", "-q.id", ".id"),
            ("-p", "-pnebula", "nebula"),
            ("-t", "-t{{.id}}", "{{.id}}"),
        ] {
            assert_allowed(&["repos/o/r", option, value]);
            assert_allowed(&["repos/o/r", attached]);
            assert_denied(&["repos/o/r", option]);
        }
    }

    #[test]
    fn rejected_request_and_input_options_are_fixed() {
        for values in [
            vec!["repos/o/r", "--method", "DELETE"],
            vec!["repos/o/r", "--method=DELETE"],
            vec!["repos/o/r", "-X", "DELETE"],
            vec!["repos/o/r", "-XDELETE"],
            vec!["repos/o/r", "--input", "/tmp/body"],
            vec!["repos/o/r", "--input=/tmp/body"],
            vec!["repos/o/r", "--", "--method", "DELETE"],
            vec!["repos/o/r", "--cache", "1h"],
        ] {
            assert_denied(&values);
        }
    }

    #[test]
    fn allows_response_flags_and_forces_get() {
        let child = build_arguments(args(&[
            "repos/o/r/issues",
            "-Fstate=open",
            "--jq",
            ".",
            "--paginate",
        ]))
        .unwrap();
        assert_eq!(
            &child[..3],
            [
                OsString::from("api"),
                OsString::from("--hostname"),
                OsString::from("github.com")
            ]
        );
        assert_eq!(
            &child[child.len() - 2..],
            [OsString::from("--method"), OsString::from("GET")]
        );
    }

    #[test]
    fn rejects_input_method_and_field_indirection() {
        for values in [
            vec!["repos/o/r", "--input", "/tmp/body"],
            vec!["repos/o/r", "--method=POST"],
            vec!["repos/o/r", "-XDELETE"],
            vec!["repos/o/r", "-F", "body=@/tmp/body"],
            vec!["repos/o/r", "--raw-field=query=@-"],
            vec!["repos/o/r", "--", "--method", "DELETE"],
        ] {
            assert!(build_arguments(args(&values)).is_err(), "{values:?}");
        }
    }

    #[test]
    fn rejects_framing_headers_with_spaces_and_mixed_case() {
        let error =
            build_arguments(args(&["repos/o/r", "--header= HoST : example.com"])).unwrap_err();
        assert!(
            error
                .to_string()
                .contains("framing headers are not allowed")
        );
    }

    #[test]
    fn rejects_method_override_headers_and_extra_endpoints() {
        assert!(
            build_arguments(args(&["repos/o/r", "-H", "X-HTTP-Method-Override: DELETE"])).is_err()
        );
        assert!(build_arguments(args(&["repos/o/r", "repos/o/other"])).is_err());
    }

    #[test]
    fn only_a_help_flag_can_omit_the_endpoint() {
        for option in [
            "--template",
            "-t",
            "--jq",
            "-q",
            "--preview",
            "-p",
            "--header",
            "-H",
        ] {
            let error = build_arguments(args(&[option, "--help"])).unwrap_err();
            assert_eq!(
                error.to_string(),
                "gh-api-get: exactly one API endpoint is required"
            );
            assert_allowed(&[option, "--help", "repos/o/r"]);
            assert_allowed(&[option, "--help", "--help"]);
        }
        assert_allowed(&["--help", "--silent"]);
        assert_denied(&["--help", "repos/o/r", "repos/o/other"]);
    }

    #[test]
    fn rejects_external_endpoints_and_untrusted_hosts() {
        for values in [
            vec!["https://example.com/x"],
            vec!["HTTPS://example.com/x"],
            vec!["//example.com/x"],
            vec!["http://169.254.169.254/latest/meta-data"],
            vec!["repos/o/r", "--hostname", "example.com"],
        ] {
            assert!(build_arguments(args(&values)).is_err(), "{values:?}");
        }
    }

    #[test]
    fn endpoints_must_not_expand_repository_placeholders() {
        for endpoint in [
            "{owner}",
            "repos/{owner}/r",
            "repos/o/{repo}",
            "repos/o/r/branches/{branch}",
        ] {
            let error = build_arguments(args(&[endpoint])).unwrap_err();
            assert!(error.to_string().contains("local repository metadata"));
            assert!(!error.to_string().contains(endpoint));
        }
        for endpoint in [
            "repos/o/r",
            "repos/%7Bowner%7D/r",
            "repos/o/%7Brepo%7D",
            "repos/o/r/branches/%7Bbranch%7D",
        ] {
            assert_allowed(&[endpoint]);
        }
    }

    #[test]
    fn rejected_values_are_not_echoed() {
        let field_secret = "token={owner}-sensitive-value";
        let field_error =
            build_arguments(args(&["repos/o/r", "--raw-field", field_secret])).unwrap_err();
        assert!(!field_error.to_string().contains(field_secret));

        let jq_secret = "env.SAFE_FETCH_SECRET_VALUE";
        let jq_error = build_arguments(args(&["repos/o/r", "--jq", jq_secret])).unwrap_err();
        assert!(!jq_error.to_string().contains(jq_secret));
    }

    #[test]
    fn rejects_jq_environment_access() {
        for values in [
            vec!["repos/o/r", "--jq", "env.GH_TOKEN"],
            vec!["repos/o/r", "-q$ENV.GH_TOKEN"],
        ] {
            assert!(build_arguments(args(&values)).is_err(), "{values:?}");
        }
    }

    #[test]
    fn preserves_non_utf8_endpoint_bytes() {
        let endpoint = OsString::from_vec(b"repos/o/r/\xff".to_vec());
        let child = build_arguments(vec![endpoint.clone()]).unwrap();
        assert!(child.contains(&endpoint));
    }

    proptest! {
        #[test]
        fn unknown_long_options_are_default_denied(name in "[a-z]{1,24}") {
            let flag = format!("--{name}");
            prop_assume!(!LONG_NO_VALUE.contains(&flag.as_str()));
            prop_assume!(!LONG_VALUE.iter().any(|allowed| allowed.as_ref() == flag));
            prop_assume!(flag != "--method" && flag != "--input");
            prop_assert!(build_arguments(vec![
                OsString::from("repos/o/r"),
                OsString::from(flag),
            ]).is_err());
        }

        #[test]
        fn every_header_control_byte_is_denied(
            prefix in "[ -~]{0,16}",
            control in prop::sample::select(
                (0u8..=0x1f).chain(std::iter::once(0x7f)).collect::<Vec<_>>()
            ),
            suffix in "[ -~]{0,16}",
        ) {
            let mut header = format!("X-Test: {prefix}").into_bytes();
            header.push(control);
            header.extend(suffix.bytes());
            prop_assert!(build_arguments(vec![
                OsString::from("repos/o/r"),
                OsString::from("--header"),
                OsString::from_vec(header),
            ]).is_err());
        }

        #[test]
        fn absolute_endpoint_schemes_are_denied(
            scheme in "[A-Za-z][A-Za-z0-9+.-]{0,12}"
        ) {
            let endpoint = format!("{scheme}:resource");
            prop_assert!(build_arguments(vec![OsString::from(endpoint)]).is_err());
        }
    }
}
