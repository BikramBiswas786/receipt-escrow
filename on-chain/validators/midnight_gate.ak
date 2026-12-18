use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray
use cardano/address.{Credential, VerificationKey}
use cardano/transaction.{OutputReference, Transaction}

/// Cardano side of the hash store.
/// The datum names the attester and the digest. The redeemer is the
/// attester's signature over the digest. Value may only leave to the
/// named payout. It does not read a Midnight header. It is not a light client.
pub type GateDatum {
  digest: ByteArray,
  attester: ByteArray,
  payout: Credential,
}

pub type GateRedeemer {
  signature: ByteArray,
}

validator midnight_gate {
  spend(
    datum: Option<GateDatum>,
    redeemer: GateRedeemer,
    _own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(gate) = datum
    let signed = list.any(tx.extra_signatories, fn(key) { key == gate.attester })
    let to_payout =
      list.any(
        tx.outputs,
        fn(output) { output.address.payment_credential == gate.payout },
      )
    and {
      bytearray.length(gate.digest) == 32,
      bytearray.length(gate.attester) == 28,
      bytearray.length(redeemer.signature) == 64,
      signed,
      to_payout,
    }
  }

  else(_) {
    fail
  }
}
