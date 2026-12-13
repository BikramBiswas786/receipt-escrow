use aiken/collection/list
use cardano/address.{Script, from_script}
use cardano/assets.{
  difference, from_lovelace, is_zero, lovelace_of, without_lovelace, zero,
}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, find_input, placeholder,
}

/// Pays the network fee for a firewall transaction, up to 2 ADA.
/// The treasury input is not the fee input. What remains comes back here.
/// Collateral is still a verification-key UTxO; Cardano requires that, and
/// this script does not pretend otherwise. That key holds dust, not the vault.
pub const fee_cap: Int = 2_000_000

validator sponsor(firewall: ByteArray) {
  spend(
    _datum: Option<Int>,
    _redeemer: Int,
    own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(own) = find_input(tx.inputs, own_ref)
    expect Script(mine) = own.output.address.payment_credential
    let paired =
      list.any(
        tx.inputs,
        fn(input) { input.output.address.payment_credential == Script(firewall) },
      )
    let refunded =
      list.any(
        tx.outputs,
        fn(output) {
          and {
            output.address.payment_credential == Script(mine),
            lovelace_of(output.value) >= lovelace_of(own.output.value) - fee_cap,
            is_zero(difference(without_lovelace(own.output.value), without_lovelace(output.value))),
            is_zero(difference(without_lovelace(output.value), without_lovelace(own.output.value))),
          }
        },
      )
    paired && refunded && is_zero(tx.mint)
  }

  else(_) {
    fail
  }
}

const firewall_hash: ByteArray =
  #"11111111111111111111111111111111111111111111111111111111"

const sponsor_hash: ByteArray =
  #"22222222222222222222222222222222222222222222222222222222"

fn ref(index: Int) -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: index,
  }
}

fn coin(index: Int, hash: ByteArray, n: Int) -> Input {
  Input {
    output_reference: ref(index),
    output: Output {
      address: from_script(hash),
      value: from_lovelace(n),
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn back(n: Int) -> Output {
  Output {
    address: from_script(sponsor_hash),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn tx_of(inputs: List<Input>, outputs: List<Output>) -> Transaction {
  Transaction { ..placeholder, inputs, outputs, mint: zero }
}

fn run(tx: Transaction) {
  sponsor.spend(firewall_hash, None, 0, ref(0), tx)
}

test sponsor_pays_a_fee_beside_the_firewall() {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(8_500_000)],
    ),
  )
}

test sponsor_refuses_to_pay_without_the_firewall() fail {
  run(tx_of([coin(0, sponsor_hash, 10_000_000)], [back(8_500_000)]))
}

test sponsor_refuses_a_drain_past_the_cap() fail {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(7_000_000)],
    ),
  )
}
