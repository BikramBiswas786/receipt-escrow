use aiken/collection/list
use cardano/address.{Script, from_script}
use cardano/assets.{
  difference, from_lovelace, is_zero, lovelace_of, without_lovelace, zero,
}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, find_input, placeholder,
}

/// Pays the network fee for one of our firewall inputs, up to 2 ADA.
/// The owner must sign, unless the transaction spends the named firewall
/// (a silent recovery). A stranger's output at the same script is not enough.
/// One sponsor input per transaction. The lovelace that leaves equals tx.fee.
pub const fee_cap: Int = 2_000_000

validator sponsor(firewall: ByteArray, owner: ByteArray) {
  spend(
    _datum: Option<Int>,
    _redeemer: Int,
    own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(own) = find_input(tx.inputs, own_ref)
    expect Script(mine) = own.output.address.payment_credential
    let firewall_inputs =
      list.filter(
        tx.inputs,
        fn(input) { input.output.address.payment_credential == Script(firewall) },
      )
    let sponsor_inputs =
      list.filter(
        tx.inputs,
        fn(input) { input.output.address.payment_credential == Script(mine) },
      )
    let refunds =
      list.filter(
        tx.outputs,
        fn(output) { output.address.payment_credential == Script(mine) },
      )
    expect [refund] = refunds
    let paid = lovelace_of(own.output.value) - lovelace_of(refund.value)
    let signed = list.any(tx.extra_signatories, fn(key) { key == owner })
    let silent = list.length(firewall_inputs) == 1
    and {
      list.length(firewall_inputs) == 1,
      list.length(sponsor_inputs) == 1,
      signed || silent,
      paid == tx.fee,
      paid > 0,
      paid <= fee_cap,
      is_zero(difference(without_lovelace(own.output.value), without_lovelace(refund.value))),
      is_zero(difference(without_lovelace(refund.value), without_lovelace(own.output.value))),
      is_zero(tx.mint),
    }
  }

  else(_) {
    fail
  }
}

const firewall_hash: ByteArray =
  #"11111111111111111111111111111111111111111111111111111111"

const sponsor_hash: ByteArray =
  #"22222222222222222222222222222222222222222222222222222222"

const owner: ByteArray =
  #"33333333333333333333333333333333333333333333333333333333"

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

fn tx_of(inputs: List<Input>, outputs: List<Output>, fee: Int, signers: List<ByteArray>) -> Transaction {
  Transaction { ..placeholder, inputs, outputs, mint: zero, fee, extra_signatories: signers }
}

fn run(tx: Transaction) {
  sponsor.spend(firewall_hash, owner, None, 0, ref(0), tx)
}

test sponsor_pays_its_own_fee_beside_one_firewall() {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(8_500_000)],
      1_500_000,
      [owner],
    ),
  )
}

test sponsor_pays_a_silent_recovery_without_the_owner() {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(8_500_000)],
      1_500_000,
      [],
    ),
  )
}

test sponsor_refuses_to_pay_without_the_firewall() fail {
  run(tx_of([coin(0, sponsor_hash, 10_000_000)], [back(8_500_000)], 1_500_000, [owner]))
}

test sponsor_refuses_a_drain_past_the_cap() fail {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(7_000_000)],
      3_000_000,
      [owner],
    ),
  )
}

test sponsor_refuses_a_stranger_without_firewall_or_owner() fail {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, #"44444444444444444444444444444444444444444444444444444444", 5_000_000)],
      [back(8_500_000)],
      1_500_000,
      [],
    ),
  )
}

test sponsor_refuses_two_sponsor_inputs() fail {
  run(
    tx_of(
      [
        coin(0, sponsor_hash, 10_000_000),
        coin(2, sponsor_hash, 10_000_000),
        coin(1, firewall_hash, 5_000_000),
      ],
      [back(8_500_000)],
      1_500_000,
      [owner],
    ),
  )
}

test sponsor_refuses_a_fee_that_is_not_the_real_fee() fail {
  run(
    tx_of(
      [coin(0, sponsor_hash, 10_000_000), coin(1, firewall_hash, 5_000_000)],
      [back(8_500_000)],
      1,
      [owner],
    ),
  )
}
