use aiken/collection/list
use cardano/address.{VerificationKey, from_verification_key}
use cardano/assets.{
  Assets, difference, is_zero, lovelace_of, merge, without_lovelace, zero,
}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, find_input,
}

pub const test_token_name = "hello world"

pub const test_policy_id =
  #"00000000000000000000000000000000000000000000000000000000"

pub fn mock_output_reference(index: Int) -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: index,
  }
}

pub fn mock_input(output_reference: OutputReference) -> Input {
  Input {
    output_reference,
    output: Output {
      address: from_verification_key(
        #"00000000000000000000000000000000000000000000000000000000",
      ),
      value: zero,
      datum: NoDatum,
      reference_script: None,
    },
  }
}

/// A claim is paid only if every lovelace and every other token on the
/// script input is present on outputs whose payment credential is the
/// beneficiary. Stake credentials are ignored, so a base address and a
/// delegated address of the same key both count. Extra lovelace is allowed.
/// A mempool copy that changes the destination fails this check.
pub fn releases_to(
  tx: Transaction,
  beneficiary: ByteArray,
  own_ref: OutputReference,
) -> Bool {
  expect Some(input) = find_input(tx.inputs, own_ref)
  let needed = input.output.value
  let paid = paid_to(tx.outputs, beneficiary)
  and {
    lovelace_of(paid) >= lovelace_of(needed),
    same_tokens(without_lovelace(needed), without_lovelace(paid)),
  }
}

fn paid_to(outputs: List<Output>, beneficiary: ByteArray) -> Assets {
  list.foldl(
    outputs,
    zero,
    fn(output, acc) {
      when output.address.payment_credential is {
        VerificationKey(hash) ->
          if hash == beneficiary {
            merge(acc, output.value)
          } else {
            acc
          }
        _ -> acc
      }
    },
  )
}

fn same_tokens(needed: Assets, paid: Assets) -> Bool {
  is_zero(difference(needed, paid)) && is_zero(difference(paid, needed))
}
