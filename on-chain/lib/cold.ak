use wots256.{verify}

/// Cold-path signature check. firewall.ak calls this and does not inline the
/// hash walk. Replacing this module is the seam. This implementation is
/// Winternitz over blake2b-256. It is not ML-DSA and not CIP-0206.
pub fn accepts(pubkey: List<ByteArray>, signature: List<ByteArray>, digest: ByteArray) -> Bool {
  verify(pubkey, signature, digest)
}

test cold_refuses_an_empty_signature() {
  !accepts([], [], #"")
}
