use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray

/// Step 1 locks blake2b_256(beneficiary || nonce || wots_sig_hash).
/// Step 2 reveals those bytes only by spending the commit output.
/// A different recipient does not match the committed beneficiary.
pub fn commit_of(beneficiary: ByteArray, nonce: ByteArray, sig_hash: ByteArray) -> ByteArray {
  blake2b_256(bytearray.concat(beneficiary, bytearray.concat(nonce, sig_hash)))
}

pub fn reveal_ok(
  commit: ByteArray,
  beneficiary: ByteArray,
  nonce: ByteArray,
  sig_hash: ByteArray,
  claimed: ByteArray,
) -> Bool {
  beneficiary == claimed && commit == commit_of(beneficiary, nonce, sig_hash)
}

test commit_reveal_accepts_the_committed_recipient() {
  let beneficiary = #"aa"
  let nonce = #"01"
  let sig_hash = #"bb"
  let commit = commit_of(beneficiary, nonce, sig_hash)
  reveal_ok(commit, beneficiary, nonce, sig_hash, beneficiary)
}

test commit_reveal_refuses_a_different_recipient() fail {
  let beneficiary = #"aa"
  let nonce = #"01"
  let sig_hash = #"bb"
  let commit = commit_of(beneficiary, nonce, sig_hash)
  reveal_ok(commit, beneficiary, nonce, sig_hash, #"cc")
}

test commit_reveal_refuses_a_replayed_nonce() fail {
  let beneficiary = #"aa"
  let nonce = #"01"
  let sig_hash = #"bb"
  let commit = commit_of(beneficiary, nonce, sig_hash)
  reveal_ok(commit, beneficiary, #"02", sig_hash, beneficiary)
}
