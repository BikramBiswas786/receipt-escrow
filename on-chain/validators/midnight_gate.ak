use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray
use cardano/transaction.{OutputReference, Transaction}

/// Cardano side of the hash bridge.
/// The datum is the local keel digest. The redeemer is the Midnight
/// attestation hash. This spends only when Midnight's hash is the
/// blake2b-256 of the digest this vault already committed.
/// It does not read a Midnight header. It is not a light client.
pub type MidnightReceipt {
  attestation: ByteArray,
}

validator midnight_gate {
  spend(
    datum: Option<ByteArray>,
    redeemer: MidnightReceipt,
    _own_ref: OutputReference,
    _tx: Transaction,
  ) {
    expect Some(digest) = datum
    and {
      bytearray.length(digest) == 32,
      bytearray.length(redeemer.attestation) == 32,
      blake2b_256(digest) == redeemer.attestation,
    }
  }

  else(_) {
    fail
  }
}
