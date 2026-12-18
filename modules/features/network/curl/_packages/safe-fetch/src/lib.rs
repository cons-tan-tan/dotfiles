pub mod curl_policy;
pub mod gh_policy;
pub mod process;

use std::fmt;

#[derive(Debug, Eq, PartialEq)]
pub struct PolicyError {
    message: String,
}

impl PolicyError {
    pub fn new(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
        }
    }
}

impl fmt::Display for PolicyError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(&self.message)
    }
}

impl std::error::Error for PolicyError {}

fn split_long(argument: &[u8]) -> (&[u8], Option<&[u8]>) {
    let mut parts = argument.splitn(2, |byte| *byte == b'=');
    (parts.next().unwrap_or_default(), parts.next())
}

fn find_flag(flag: &[u8], allowed: &[&'static str]) -> Option<&'static str> {
    allowed
        .iter()
        .copied()
        .find(|candidate| flag == candidate.as_bytes())
}

fn find_value_flag<T: Copy>(flag: &[u8], allowed: &[(&str, T)]) -> Option<T> {
    allowed
        .iter()
        .find_map(|(name, option)| (flag == name.as_bytes()).then_some(*option))
}

fn contains(haystack: &[u8], needle: &[u8]) -> bool {
    haystack
        .windows(needle.len())
        .any(|window| window == needle)
}

fn contains_ascii_case_insensitive(value: &[u8], needle: &[u8]) -> bool {
    value
        .windows(needle.len())
        .any(|window| window.eq_ignore_ascii_case(needle))
}

fn contains_control(value: &[u8]) -> bool {
    value.iter().any(u8::is_ascii_control)
}

fn is_unsafe_header_name(name: &[u8]) -> bool {
    const FRAMING_HEADERS: &[&[u8]] = &[
        b"connection",
        b"content-length",
        b"expect",
        b"host",
        b"keep-alive",
        b"proxy-connection",
        b"te",
        b"trailer",
        b"transfer-encoding",
        b"upgrade",
    ];
    let name = name.trim_ascii();
    name.is_empty()
        || contains_ascii_case_insensitive(name, b"method")
        || FRAMING_HEADERS
            .iter()
            .any(|header| name.eq_ignore_ascii_case(header))
}
