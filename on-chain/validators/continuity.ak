use aiken/collection/list.{any}
use aiken/primitive/bytearray
use cardano/address.{Script}
use cardano/transaction.{OutputReference, Transaction}
use continuity_bind.{binds}

/// Companion lock. Does not verify ML-DSA. Binds the hash of an ML-DSA-65
/// public key and the hash of a Q-VITRN profile. Moves only in a transaction
/// that also spends the named firewall script.
pub type Continuity {
  family: ByteArray,
  version: Int,
  firewall_hash: ByteArray,
  mldsa_commit: ByteArray,
  qvitrn_commit: ByteArray,
}

pub type Reveal {
  mldsa_public: ByteArray,
  qvitrn_profile: ByteArray,
}

validator continuity {
  spend(
    datum: Option<Continuity>,
    redeemer: Reveal,
    _own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(lock) = datum
    let Reveal { mldsa_public, qvitrn_profile } = redeemer
    let Transaction { inputs, .. } = tx
    let firewall_spent =
      any(
        inputs,
        fn(input) {
          when input.output.address.payment_credential is {
            Script(hash) -> hash == lock.firewall_hash
            _ -> False
          }
        },
      )
    and {
      lock.family != #"",
      lock.version >= 1,
      bytearray.length(lock.firewall_hash) == 28,
      binds(lock.mldsa_commit, mldsa_public),
      binds(lock.qvitrn_commit, qvitrn_profile),
      firewall_spent,
    }
  }

  else(_) {
    fail
  }
}
