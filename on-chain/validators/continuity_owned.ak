use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray
use cardano/address.{Credential, Script, VerificationKey, from_script, from_verification_key}
use cardano/assets.{from_lovelace, lovelace_of}
use cardano/transaction.{
  Datum, InlineDatum, Input, NoDatum, Output, OutputReference, Transaction, find_input,
  placeholder,
}
use continuity_bind.{binds}

/// Next continuity lock. The live `continuity.ak` script is unchanged.
/// The vault is named by the firewall script hash, which does not change
/// when a heartbeat spends one output and creates another. The owner must
/// sign. Value goes to the owner or back onto this same datum.
pub type OwnedContinuity {
  family: ByteArray,
  version: Int,
  firewall_hash: ByteArray,
  owner: ByteArray,
  payout: Credential,
  mldsa_commit: ByteArray,
  qvitrn_commit: ByteArray,
}

pub type Reveal {
  mldsa_public: ByteArray,
  qvitrn_profile: ByteArray,
}

validator continuity_owned {
  spend(
    datum: Option<OwnedContinuity>,
    redeemer: Reveal,
    own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(lock) = datum
    let Reveal { mldsa_public, qvitrn_profile } = redeemer
    expect Some(own) = find_input(tx.inputs, own_ref)
    let firewall_spent =
      list.any(
        tx.inputs,
        fn(input) {
          when input.output.address.payment_credential is {
            Script(hash) -> hash == lock.firewall_hash
            _ -> False
          }
        },
      )
    let signed = list.any(tx.extra_signatories, fn(key) { key == lock.owner })
    let to_owner =
      list.any(
        tx.outputs,
        fn(output) {
          and {
            output.address.payment_credential == lock.payout,
            lovelace_of(output.value) >= lovelace_of(own.output.value),
          }
        },
      )
    let back_to_lock =
      list.any(
        tx.outputs,
        fn(output) {
          and {
            output.address.payment_credential == own.output.address.payment_credential,
            lovelace_of(output.value) >= lovelace_of(own.output.value),
            output.datum == own.output.datum,
          }
        },
      )
    and {
      lock.family != #"",
      lock.version >= 2,
      bytearray.length(lock.firewall_hash) == 28,
      bytearray.length(lock.owner) == 28,
      binds(lock.mldsa_commit, mldsa_public),
      binds(lock.qvitrn_commit, qvitrn_profile),
      firewall_spent,
      signed,
      to_owner || back_to_lock,
    }
  }

  else(_) {
    fail
  }
}

const firewall_hash: ByteArray =
  #"11111111111111111111111111111111111111111111111111111111"

const lock_hash: ByteArray =
  #"22222222222222222222222222222222222222222222222222222222"

const owner: ByteArray =
  #"33333333333333333333333333333333333333333333333333333333"

fn ref(index: Int) -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: index,
  }
}

fn lock_datum() -> OwnedContinuity {
  OwnedContinuity {
    family: #"6b65656c",
    version: 2,
    firewall_hash,
    owner,
    payout: VerificationKey(owner),
    mldsa_commit: blake2b_256(#"aa"),
    qvitrn_commit: blake2b_256(#"bb"),
  }
}

fn coin(index: Int, hash: ByteArray, n: Int, datum: Datum) -> Input {
  Input {
    output_reference: ref(index),
    output: Output {
      address: from_script(hash),
      value: from_lovelace(n),
      datum,
      reference_script: None,
    },
  }
}

fn pay_key(n: Int) -> Output {
  Output {
    address: from_verification_key(owner),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn tx_of(inputs: List<Input>, outputs: List<Output>, signers: List<ByteArray>) -> Transaction {
  Transaction { ..placeholder, inputs, outputs, extra_signatories: signers }
}

fn run(tx: Transaction) {
  continuity_owned.spend(Some(lock_datum()), Reveal { mldsa_public: #"aa", qvitrn_profile: #"bb" }, ref(0), tx)
}

test owned_continuity_pays_the_named_owner() {
  let datum = lock_datum()
  run(
    tx_of(
      [
        coin(0, lock_hash, 21_000_000, InlineDatum(datum)),
        coin(1, firewall_hash, 5_000_000, NoDatum),
      ],
      [pay_key(21_000_000)],
      [owner],
    ),
  )
}

test owned_continuity_refuses_a_stranger_vault() fail {
  let datum = lock_datum()
  run(
    tx_of(
      [
        coin(0, lock_hash, 21_000_000, InlineDatum(datum)),
        coin(9, #"44444444444444444444444444444444444444444444444444444444", 5_000_000, NoDatum),
      ],
      [pay_key(21_000_000)],
      [owner],
    ),
  )
}

test owned_continuity_refuses_a_missing_signature() fail {
  let datum = lock_datum()
  run(
    tx_of(
      [
        coin(0, lock_hash, 21_000_000, InlineDatum(datum)),
        coin(1, firewall_hash, 5_000_000, NoDatum),
      ],
      [pay_key(21_000_000)],
      [],
    ),
  )
}

test owned_continuity_refuses_a_different_address() fail {
  let datum = lock_datum()
  run(
    tx_of(
      [
        coin(0, lock_hash, 21_000_000, InlineDatum(datum)),
        coin(1, firewall_hash, 5_000_000, NoDatum),
      ],
      [
        Output {
          address: from_script(firewall_hash),
          value: from_lovelace(21_000_000),
          datum: NoDatum,
          reference_script: None,
        },
      ],
      [owner],
    ),
  )
}

test owned_continuity_survives_a_heartbeat() {
  let datum = lock_datum()
  // A second open still works: the vault is the firewall script, not one output.
  run(
    tx_of(
      [
        coin(0, lock_hash, 21_000_000, InlineDatum(datum)),
        coin(7, firewall_hash, 5_000_000, NoDatum),
      ],
      [pay_key(21_000_000)],
      [owner],
    ),
  )
}
