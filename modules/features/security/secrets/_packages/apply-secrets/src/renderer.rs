use serde_json::{Map, Value};

const HEADER: &str = "# Managed by apply-secrets - do not edit directly";

pub fn render_ssh_config(bytes: &[u8]) -> Result<Vec<u8>, String> {
    let document: Value = serde_json::from_slice(bytes)
        .map_err(|error| format!("invalid decrypted JSON: {error}"))?;
    let root = document
        .as_object()
        .ok_or_else(|| "top-level value must be an object".to_owned())?;
    let hosts = root
        .get("hosts")
        .ok_or_else(|| "top-level hosts is required".to_owned())?
        .as_array()
        .ok_or_else(|| "top-level hosts must be an array".to_owned())?;

    let mut output = String::from(HEADER);
    output.push_str("\n\n");
    for host in hosts {
        render_host(host, &mut output)?;
    }
    Ok(output.into_bytes())
}

fn render_host(host: &Value, output: &mut String) -> Result<(), String> {
    let object = host
        .as_object()
        .ok_or_else(|| "host entries must be objects".to_owned())?;
    render_host_patterns(object, output)?;
    let options = object
        .get("options")
        .ok_or_else(|| "host entries must define options".to_owned())?
        .as_object()
        .ok_or_else(|| "options must be an object".to_owned())?;

    for (name, value) in options {
        if value.is_null() {
            continue;
        }
        if !valid_option_name(name) {
            return Err("option names must be OpenSSH keywords".to_owned());
        }
        output.push_str("    ");
        output.push_str(name);
        output.push(' ');
        match value {
            Value::String(text) if text.contains(['\r', '\n']) => {
                return Err("option values must not contain line breaks".to_owned());
            }
            Value::String(text) => output.push_str(text),
            Value::Number(number) => output.push_str(&jq_number(number)?),
            Value::Bool(enabled) => output.push_str(if *enabled { "yes" } else { "no" }),
            _ => return Err("option values must be scalar".to_owned()),
        }
        output.push('\n');
    }
    output.push('\n');
    Ok(())
}

fn render_host_patterns(object: &Map<String, Value>, output: &mut String) -> Result<(), String> {
    let values: &[Value] = if let Some(patterns) = object.get("patterns_unencrypted") {
        patterns
            .as_array()
            .ok_or_else(|| "patterns_unencrypted must be an array".to_owned())?
    } else if let Some(host) = object.get("host_unencrypted") {
        std::slice::from_ref(host)
    } else {
        return Err("host entries must define host_unencrypted or patterns_unencrypted".to_owned());
    };
    if values.is_empty() {
        return Err("patterns_unencrypted must not be empty".to_owned());
    }

    output.push_str("Host ");
    for (index, value) in values.iter().enumerate() {
        let pattern = value.as_str().unwrap_or_default();
        if pattern.is_empty() || pattern.chars().any(|c| c.is_whitespace() || c.is_control()) {
            return Err(
                "host patterns must be non-empty strings without whitespace or control characters"
                    .to_owned(),
            );
        }
        if index > 0 {
            output.push(' ');
        }
        output.push_str(pattern);
    }
    output.push('\n');
    Ok(())
}

fn valid_option_name(name: &str) -> bool {
    let mut bytes = name.bytes();
    matches!(bytes.next(), Some(byte) if byte.is_ascii_alphabetic())
        && bytes.all(|byte| byte.is_ascii_alphanumeric())
}

fn jq_number(value: &serde_json::Number) -> Result<String, String> {
    let raw = value.as_str();
    let (negative, unsigned) = raw
        .strip_prefix('-')
        .map_or((false, raw), |value| (true, value));
    let (mantissa, explicit_exponent) =
        if let Some((mantissa, exponent)) = unsigned.split_once(['e', 'E']) {
            let exponent = exponent
                .parse::<i64>()
                .map_err(|_| "number exponent is out of range".to_owned())?;
            (mantissa, exponent)
        } else {
            (unsigned, 0)
        };
    let fractional_digits = mantissa
        .split_once('.')
        .map_or(0usize, |(_, fraction)| fraction.len());
    let mut coefficient = mantissa
        .chars()
        .filter(|c| *c != '.')
        .skip_while(|c| *c == '0')
        .collect::<String>();
    let all_zero = coefficient.is_empty();
    if all_zero {
        coefficient.push('0');
    }

    let digit_count =
        i64::try_from(coefficient.len()).map_err(|_| "number has too many digits".to_owned())?;
    let fractional_digits = i64::try_from(fractional_digits)
        .map_err(|_| "number has too many fractional digits".to_owned())?;
    let exponent = explicit_exponent
        .checked_sub(fractional_digits)
        .ok_or_else(|| "number exponent is out of range".to_owned())?;
    let adjusted_exponent = exponent
        .checked_add(digit_count - 1)
        .ok_or_else(|| "number exponent is out of range".to_owned())?;

    let mut rendered = if exponent > 0 || adjusted_exponent < -6 {
        let mut scientific = String::new();
        scientific.push(coefficient.as_bytes()[0] as char);
        if coefficient.len() > 1 {
            scientific.push('.');
            scientific.push_str(&coefficient[1..]);
        }
        scientific.push('E');
        if adjusted_exponent >= 0 {
            scientific.push('+');
        }
        scientific.push_str(&adjusted_exponent.to_string());
        scientific
    } else {
        let decimal_position = digit_count + exponent;
        if decimal_position <= 0 {
            let zero_count = usize::try_from(-decimal_position)
                .map_err(|_| "number exponent is out of range".to_owned())?;
            format!("0.{}{coefficient}", "0".repeat(zero_count))
        } else if decimal_position < digit_count {
            let decimal_position = usize::try_from(decimal_position)
                .map_err(|_| "number exponent is out of range".to_owned())?;
            format!(
                "{}.{}",
                &coefficient[..decimal_position],
                &coefficient[decimal_position..]
            )
        } else {
            coefficient
        }
    };
    if negative && !all_zero {
        rendered.insert(0, '-');
    }
    Ok(rendered)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn renders_ordered_hosts_and_scalars() {
        let rendered = render_ssh_config(
            br#"{
              "hosts": [
                {
                  "host_unencrypted": "work",
                  "options": {
                    "HostName": "192.0.2.10",
                    "Port": 2222,
                    "Score": 1.50,
                    "ForwardAgent": false,
                    "Ignored": null
                  }
                },
                {
                  "patterns_unencrypted": ["lab", "lab.local"],
                  "options": {"User": "alice"}
                }
              ]
            }"#,
        )
        .unwrap();
        assert_eq!(
            String::from_utf8(rendered).unwrap(),
            "\
# Managed by apply-secrets - do not edit directly

Host work
    HostName 192.0.2.10
    Port 2222
    Score 1.50
    ForwardAgent no

Host lab lab.local
    User alice

"
        );
    }

    #[test]
    fn pattern_lists_take_precedence_even_when_malformed() {
        let mut host = serde_json::json!({
            "host_unencrypted": "fallback",
            "patterns_unencrypted": ["one", "two"],
            "options": {}
        });
        let mut output = String::new();
        render_host(&host, &mut output).unwrap();
        assert_eq!(output, "Host one two\n\n");

        host["patterns_unencrypted"] = serde_json::json!([]);
        assert_eq!(
            render_host(&host, &mut String::new()).unwrap_err(),
            "patterns_unencrypted must not be empty"
        );

        for invalid in [
            serde_json::json!("one"),
            serde_json::json!([42]),
            serde_json::json!([""]),
        ] {
            host["patterns_unencrypted"] = invalid;
            assert!(render_host(&host, &mut String::new()).is_err());
        }
    }

    #[test]
    fn rejects_invalid_shapes_and_injection() {
        for fixture in [
            br#"{"#.as_slice(),
            br#"{}"#.as_slice(),
            br#"{"hosts":{}}"#.as_slice(),
            br#"{"hosts":[{"host_unencrypted":"bad host","options":{}}]}"#.as_slice(),
            br#"{"hosts":[{"host_unencrypted":"ok","options":{"Bad-Key":"x"}}]}"#.as_slice(),
            br#"{"hosts":[{"host_unencrypted":"ok","options":{"HostName":"x\nHost evil"}}]}"#
                .as_slice(),
            br#"{"hosts":[{"host_unencrypted":"ok","options":{"HostName":[]}}]}"#.as_slice(),
        ] {
            assert!(render_ssh_config(fixture).is_err());
        }
    }

    #[test]
    fn renders_numbers_like_jq_tostring() {
        let fixture = br#"{
          "hosts": [{
            "host_unencrypted": "work",
            "options": {
              "Decimal": 1.50,
              "Exponent": 1e20,
              "Shifted": 1.50e2,
              "Small": 1e-7,
              "Fraction": -0.00120,
              "DecimalZero": -0.00,
              "Zero": -0e3
            }
          }]
        }"#;
        let rendered = String::from_utf8(render_ssh_config(fixture).unwrap()).unwrap();
        assert!(rendered.contains("    Decimal 1.50\n"));
        assert!(rendered.contains("    Exponent 1E+20\n"));
        assert!(rendered.contains("    Shifted 150\n"));
        assert!(rendered.contains("    Small 1E-7\n"));
        assert!(rendered.contains("    Fraction -0.00120\n"));
        assert!(rendered.contains("    DecimalZero 0.00\n"));
        assert!(rendered.contains("    Zero 0E+3\n"));
    }
}
