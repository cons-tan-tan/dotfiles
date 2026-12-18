use crate::error::{AppError, Result};

pub const BEGIN_MARKER: &[u8] = b"# BEGIN cons-tan-tan/dotfiles apply-nix-settings";
pub const END_MARKER: &[u8] = b"# END cons-tan-tan/dotfiles apply-nix-settings";

#[derive(Clone, Copy)]
enum MarkerState {
    Outside,
    Inside(usize),
    Complete {
        content_start: usize,
        after_end: usize,
    },
}

pub fn render_desired(current: &[u8], snippet: &[u8]) -> Result<Vec<u8>> {
    use MarkerState::{Complete, Inside, Outside};

    let mut state = Outside;
    let mut offset = 0;
    for line in current.split_inclusive(|byte| *byte == b'\n') {
        offset += line.len();
        match (state, line.strip_suffix(b"\n").unwrap_or(line)) {
            (Outside, BEGIN_MARKER) => state = Inside(offset),
            (_, BEGIN_MARKER) => {
                return Err(AppError::new(
                    "expected exactly one matching BEGIN/END pair, or no managed block",
                ));
            }
            (Inside(content_start), END_MARKER) => {
                state = Complete {
                    content_start,
                    after_end: offset,
                };
            }
            (_, END_MARKER) => return Err(AppError::new("expected END only after BEGIN")),
            _ => {}
        }
    }

    match state {
        Outside => {
            // Appending keeps the snippet verbatim, including any missing final newline.
            let separator: &[u8] = if current.is_empty() { b"" } else { b"\n" };
            Ok([
                current,
                separator,
                BEGIN_MARKER,
                b"\n",
                snippet,
                END_MARKER,
                b"\n",
            ]
            .concat())
        }
        Inside(_) => Err(AppError::new("expected matching BEGIN/END markers")),
        Complete {
            content_start,
            after_end,
        } => {
            let mut desired = current[..content_start].to_vec();
            append_lines(&mut desired, snippet);
            append_lines(&mut desired, END_MARKER);
            append_lines(&mut desired, &current[after_end..]);
            Ok(desired)
        }
    }
}

fn append_lines(output: &mut Vec<u8>, bytes: &[u8]) {
    output.extend_from_slice(bytes);
    if !bytes.is_empty() && !bytes.ends_with(b"\n") {
        output.push(b'\n');
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn block(snippet: &[u8]) -> Vec<u8> {
        [BEGIN_MARKER, b"\n", snippet, END_MARKER, b"\n"].concat()
    }

    #[test]
    fn appends_with_the_shell_newline_contract() {
        assert_eq!(render_desired(b"", b"x = 1\n").unwrap(), block(b"x = 1\n"));

        let desired = render_desired(b"before = keep\n", b"x = 1\n").unwrap();
        assert_eq!(
            desired,
            b"before = keep\n\n"
                .iter()
                .copied()
                .chain(block(b"x = 1\n"))
                .collect::<Vec<_>>()
        );

        let desired = render_desired(b"before = keep", b"x = 1\n").unwrap();
        assert_eq!(
            desired,
            b"before = keep\n"
                .iter()
                .copied()
                .chain(block(b"x = 1\n"))
                .collect::<Vec<_>>()
        );
    }

    #[test]
    fn preserves_append_behavior_for_snippet_without_newline() {
        let desired = render_desired(b"", b"x = 1").unwrap();
        assert!(
            desired
                .windows(b"x = 1# END".len())
                .any(|window| window == b"x = 1# END")
        );
    }

    #[test]
    fn replaces_only_the_exact_pair_and_normalizes_printed_lines() {
        let current = b"before\n# BEGIN cons-tan-tan/dotfiles apply-nix-settings\nold\n# END cons-tan-tan/dotfiles apply-nix-settings\nafter";
        let desired = render_desired(current, b"new").unwrap();
        assert_eq!(
            desired,
            b"before\n# BEGIN cons-tan-tan/dotfiles apply-nix-settings\nnew\n# END cons-tan-tan/dotfiles apply-nix-settings\nafter\n"
        );
    }

    #[test]
    fn replacement_preserves_non_utf8_bytes_and_blank_lines() {
        let current = [b"\xff\n\n".as_slice(), &block(b"old\n"), b"\n\x80"].concat();
        let expected = [b"\xff\n\n".as_slice(), &block(b"new\n\n"), b"\n\x80\n"].concat();
        assert_eq!(render_desired(&current, b"new\n\n").unwrap(), expected);
    }

    #[test]
    fn crlf_markers_are_unmanaged_bytes() {
        let current = [BEGIN_MARKER, b"\r\n", END_MARKER, b"\r\n"].concat();
        let expected = [current.as_slice(), b"\n", &block(b"x\n")].concat();
        assert_eq!(render_desired(&current, b"x\n").unwrap(), expected);
    }

    #[test]
    fn rejects_missing_reversed_and_duplicate_markers() {
        for current in [
            b"# BEGIN cons-tan-tan/dotfiles apply-nix-settings\n".as_slice(),
            b"# END cons-tan-tan/dotfiles apply-nix-settings\n# BEGIN cons-tan-tan/dotfiles apply-nix-settings\n",
            b"# BEGIN cons-tan-tan/dotfiles apply-nix-settings\n# BEGIN cons-tan-tan/dotfiles apply-nix-settings\n# END cons-tan-tan/dotfiles apply-nix-settings\n",
            b"# BEGIN cons-tan-tan/dotfiles apply-nix-settings\n# END cons-tan-tan/dotfiles apply-nix-settings\n# END cons-tan-tan/dotfiles apply-nix-settings\n",
        ] {
            assert!(render_desired(current, b"x\n").is_err(), "{current:?}");
        }
    }

    #[test]
    fn partial_marker_text_is_unmanaged_content() {
        let current = b"prefix # BEGIN cons-tan-tan/dotfiles apply-nix-settings suffix\n";
        let desired = render_desired(current, b"x\n").unwrap();
        assert!(desired.starts_with(current));
    }
}
