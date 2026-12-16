use aiken/crypto.{blake2b_256}
use commit_reveal.{commit_of, reveal_ok}

/// Cold path that will not pay a recipient who was not in the commit.
/// Not the live firewall. firewall.ak is frozen.
pub type CommitDatum {
  lock: ByteArray,
}

pub fn pay(datum: CommitDatum, beneficiary: ByteArray, nonce: ByteArray, sig_hash: ByteArray, claimed: ByteArray) -> Bool {
  reveal_ok(datum.lock, beneficiary, nonce, sig_hash, claimed)
}

test cold_pays_only_the_committed_beneficiary() {
  let beneficiary = #"aa"
  let nonce = #"01"
  let sig_hash = blake2b_256(#"aa")
  let datum = CommitDatum { lock: commit_of(beneficiary, nonce, sig_hash) }
  pay(datum, beneficiary, nonce, sig_hash, beneficiary)
}
