use aiken/collection/list
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, Script, VerificationKey, from_script, from_verification_key}
use cardano/assets.{Assets, difference, from_lovelace, is_zero, lovelace_of, merge, without_lovelace, zero}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, find_input, placeholder,
}
use wots.{verify}

/// A vault whose claim is a Winternitz one-time signature, not an Ed25519 key.
/// The public key is four chain ends in the datum. The spend must pay the
/// beneficiary. When require_script is set, that beneficiary is a script hash,
/// so the funds do not land on a classical verification-key address.
pub type Vault {
  wots_pk: List<ByteArray>,
  beneficiary: Credential,
  unlock_after: Int,
  require_script: Bool,
}

pub type Open {
  signature: List<ByteArray>,
  message: Int,
}

validator wots_vault {
  spend(datum: Option<Vault>, redeemer: Open, own_ref: OutputReference, tx: Transaction) {
    expect Some(lock) = datum
    let Transaction { validity_range, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
    let open = start >= lock.unlock_after
    let signed = verify(lock.wots_pk, redeemer.signature, redeemer.message)
    let destination =
      when lock.beneficiary is {
        Script(_) -> lock.require_script
        VerificationKey(_) -> !lock.require_script
      }
    let paid = releases_to_credential(tx, lock.beneficiary, own_ref)
    and { open, signed, destination, paid }
  }

  else(_) {
    fail
  }
}

fn releases_to_credential(
  tx: Transaction,
  beneficiary: Credential,
  own_ref: OutputReference,
) -> Bool {
  expect Some(input) = find_input(tx.inputs, own_ref)
  let needed = input.output.value
  let paid = paid_to(tx.outputs, beneficiary)
  and {
    lovelace_of(paid) >= lovelace_of(needed),
    is_zero(difference(without_lovelace(needed), without_lovelace(paid)))
      && is_zero(difference(without_lovelace(paid), without_lovelace(needed))),
  }
}

fn paid_to(outputs: List<Output>, beneficiary: Credential) -> Assets {
  list.foldl(
    outputs,
    zero,
    fn(output, acc) {
      if output.address.payment_credential == beneficiary {
        merge(acc, output.value)
      } else {
        acc
      }
    },
  )
}

const script_beneficiary: ByteArray =
  #"dddddddddddddddddddddddddddddddddddddddddddddddddddddddd"

const key_beneficiary: ByteArray =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

fn own_ref() -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: 0,
  }
}

fn input_of(n: Int) -> Input {
  Input {
    output_reference: own_ref(),
    output: Output {
      address: from_script(script_beneficiary),
      value: from_lovelace(n),
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn pay_script(n: Int) -> Output {
  Output {
    address: from_script(script_beneficiary),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn pay_key(n: Int) -> Output {
  Output {
    address: from_verification_key(key_beneficiary),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn opened(start: Int, outputs: List<Output>) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [input_of(5_000_000)],
    outputs,
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
  }
}

const secret_0: ByteArray = "wots-secret-0-keel-demo-32b!!"
const secret_1: ByteArray = "wots-secret-1-keel-demo-32b!!"
const secret_2: ByteArray = "wots-secret-2-keel-demo-32b!!"
const secret_3: ByteArray = "wots-secret-3-keel-demo-32b!!"

fn demo_pk() -> List<ByteArray> {
  [
    wots.hash_n(secret_0, 15),
    wots.hash_n(secret_1, 15),
    wots.hash_n(secret_2, 15),
    wots.hash_n(secret_3, 15),
  ]
}

fn demo_sig(message: Int) -> List<ByteArray> {
  let d0 = message / 16
  let d1 = message % 16
  let c = (15 - d0) + (15 - d1)
  [
    wots.hash_n(secret_0, d0),
    wots.hash_n(secret_1, d1),
    wots.hash_n(secret_2, c / 16),
    wots.hash_n(secret_3, c % 16),
  ]
}

fn sample() -> Vault {
  Vault {
    wots_pk: demo_pk(),
    beneficiary: Script(script_beneficiary),
    unlock_after: 1_000,
    require_script: True,
  }
}

test wots_vault_opens_to_script() {
  wots_vault.spend(
    Some(sample()),
    Open { signature: demo_sig(0xA5), message: 0xA5 },
    own_ref(),
    opened(1_000, [pay_script(5_000_000)]),
  )
}

test wots_vault_refuses_classical_output() fail {
  wots_vault.spend(
    Some(sample()),
    Open { signature: demo_sig(0xA5), message: 0xA5 },
    own_ref(),
    opened(1_000, [pay_key(5_000_000)]),
  )
}

test wots_vault_refuses_bad_signature() fail {
  wots_vault.spend(
    Some(sample()),
    Open { signature: demo_sig(0x11), message: 0xA5 },
    own_ref(),
    opened(1_000, [pay_script(5_000_000)]),
  )
}

test wots_vault_refuses_early() fail {
  wots_vault.spend(
    Some(sample()),
    Open { signature: demo_sig(0xA5), message: 0xA5 },
    own_ref(),
    opened(100, [pay_script(5_000_000)]),
  )
}
