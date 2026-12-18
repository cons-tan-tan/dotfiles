use sha2::{Digest, Sha256};
use thiserror::Error;
use zeroize::Zeroizing;

pub const MAX_PLAINTEXT_BYTES: usize = 1024 * 1024;
pub const MAX_PROTECTED_BYTES: usize = MAX_PLAINTEXT_BYTES + 64 * 1024;
const MAGIC: &[u8; 8] = b"WSLDPA01";
const DIGEST_BYTES: usize = 32;
const HEADER_BYTES: usize = MAGIC.len() + DIGEST_BYTES;

#[derive(Debug, Error, PartialEq, Eq)]
pub enum EnvelopeError {
    #[error("input exceeds the 1 MiB limit")]
    InputTooLarge,
    #[error("protected envelope is truncated")]
    Truncated,
    #[error("protected envelope has an unexpected format")]
    InvalidFormat,
    #[error("protected envelope integrity check failed")]
    Integrity,
}

pub fn wrap(plaintext: &[u8]) -> Result<Vec<u8>, EnvelopeError> {
    if plaintext.len() > MAX_PLAINTEXT_BYTES {
        return Err(EnvelopeError::InputTooLarge);
    }

    let mut envelope = Vec::with_capacity(HEADER_BYTES + plaintext.len());
    envelope.extend_from_slice(MAGIC);
    envelope.extend_from_slice(&Sha256::digest(plaintext));
    envelope.extend_from_slice(plaintext);
    Ok(envelope)
}

pub fn unwrap(envelope: Vec<u8>) -> Result<Vec<u8>, EnvelopeError> {
    let envelope = Zeroizing::new(envelope);
    let (header, payload) = envelope
        .split_at_checked(HEADER_BYTES)
        .ok_or(EnvelopeError::Truncated)?;
    let digest = header
        .strip_prefix(MAGIC)
        .ok_or(EnvelopeError::InvalidFormat)?;
    if payload.len() > MAX_PLAINTEXT_BYTES {
        return Err(EnvelopeError::InputTooLarge);
    }
    if digest != &Sha256::digest(payload)[..] {
        return Err(EnvelopeError::Integrity);
    }

    Ok(payload.to_vec())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn envelope_round_trips_binary_data() {
        let plaintext = b"binary\0with\nnewlines\r\nand\xffbytes";
        assert_eq!(unwrap(wrap(plaintext).unwrap()).unwrap(), plaintext);
        assert_eq!(unwrap(wrap(b"").unwrap()).unwrap(), b"");
    }

    #[test]
    fn envelope_rejects_tampering() {
        let mut envelope = wrap(b"secret").unwrap();
        *envelope.last_mut().unwrap() ^= 1;
        assert_eq!(unwrap(envelope), Err(EnvelopeError::Integrity));
    }

    #[test]
    fn envelope_rejects_oversized_input() {
        let input = vec![0u8; MAX_PLAINTEXT_BYTES + 1];
        assert_eq!(wrap(&input), Err(EnvelopeError::InputTooLarge));
        let mut envelope = wrap(&input[..MAX_PLAINTEXT_BYTES]).unwrap();
        assert_eq!(unwrap(envelope.clone()).unwrap().len(), MAX_PLAINTEXT_BYTES);
        envelope.push(0);
        assert_eq!(unwrap(envelope), Err(EnvelopeError::InputTooLarge));
    }

    #[test]
    fn envelope_checks_header_length_before_format() {
        assert_eq!(
            unwrap(vec![0; HEADER_BYTES - 1]),
            Err(EnvelopeError::Truncated)
        );
        assert_eq!(
            unwrap(vec![0; HEADER_BYTES]),
            Err(EnvelopeError::InvalidFormat)
        );
    }
}
