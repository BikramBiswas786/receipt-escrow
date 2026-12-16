use aiken/collection/list
use aiken/crypto.{VerificationKeyHash, keccak_256}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, VerificationKey, from_verification_key}
use cardano/assets.{Assets, add, from_lovelace}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, placeholder,
}
use contracts_library/authorization.{is_authorized}
use helpers.{releases_to}

/// One script for every lock under an authorizer. Family, issuer, and version
/// live in the datum, so a new label does not mint a new script hash.
/// The claim is a Keccak-256 commitment. Either path must pay the beneficiary
/// named in the datum. Revealing the preimage does not choose the destination.
pub type Envelope {
  family: ByteArray,
  issuer: VerificationKeyHash,
  version: Int,
  claim_hash: ByteArray,
  beneficiary: VerificationKeyHash,
  unlock_after: Int,
}

pub type Claim {
  ByKey
  ByPreimage(ByteArray)
}

validator shield(authorizer: Credential) {
  spend(
    datum: Option<Envelope>,
    redeemer: Claim,
    own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
    let profile =
      and {
        lock.family != #"",
        lock.version >= 1,
        when authorizer is {
          VerificationKey(hash) -> lock.issuer == hash
          Credential.Script(_) -> True
        },
      }
    let open = start >= lock.unlock_after
    let paid = releases_to(tx, lock.beneficiary, own_ref)
    let path =
      when redeemer is {
        ByKey ->
          and {
            list.has(extra_signatories, lock.beneficiary),
            is_authorized(authorizer, extra_signatories, withdrawals),
          }
        ByPreimage(preimage) -> keccak_256(preimage) == lock.claim_hash
      }
    and { profile, open, paid, path }
  }

  else(_) {
    fail
  }
}

const who: VerificationKeyHash =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

const other: VerificationKeyHash =
  #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

const family: ByteArray = #"6b65656c"

const preimage: ByteArray = "keel-shield"

const locked: Int = 10_000_000

const policy: ByteArray =
  #"cccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

fn own_ref() -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: 0,
  }
}

fn input_of(value: Assets) -> Input {
  Input {
    output_reference: own_ref(),
    output: Output {
      address: from_verification_key(who),
      value,
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn pay(who: VerificationKeyHash, value: Assets) -> Output {
  Output {
    address: from_verification_key(who),
    value,
    datum: NoDatum,
    reference_script: None,
  }
}

fn opened(
  start: Int,
  signers: List<VerificationKeyHash>,
  outputs: List<Output>,
  value: Assets,
) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [input_of(value)],
    outputs,
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
    extra_signatories: signers,
  }
}

fn ada(n: Int) -> Assets {
  from_lovelace(n)
}

fn sample() -> Envelope {
  Envelope {
    family,
    issuer: who,
    version: 1,
    claim_hash: keccak_256(preimage),
    beneficiary: who,
    unlock_after: 1_000,
  }
}

fn run(datum: Option<Envelope>, redeemer: Claim, tx: Transaction) {
  shield.spend(VerificationKey(who), datum, redeemer, own_ref(), tx)
}

test shield_opens_by_key() {
  run(
    Some(sample()),
    ByKey,
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_opens_by_preimage() {
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(1_000, [], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_opens_with_other_family_label() {
  let base = sample()
  run(
    Some(Envelope { ..base, family: #"6f74686572" }),
    ByKey,
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_preimage_to_other() fail {
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(1_000, [], [pay(other, ada(locked))], ada(locked)),
  )
}

test shield_refuses_short_pay() fail {
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(1_000, [], [pay(who, ada(locked - 1))], ada(locked)),
  )
}

test shield_refuses_split_away() fail {
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(
      1_000,
      [],
      [pay(who, ada(1)), pay(other, ada(locked - 1))],
      ada(locked),
    ),
  )
}

test shield_refuses_key_redirect() fail {
  run(
    Some(sample()),
    ByKey,
    opened(1_000, [who], [pay(other, ada(locked))], ada(locked)),
  )
}

test shield_refuses_kept_token() fail {
  let token = ada(locked) |> add(policy, #"6b65656c", 1)
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(1_000, [], [pay(who, ada(locked))], token),
  )
}

test shield_opens_when_token_is_paid() {
  let token = ada(locked) |> add(policy, #"6b65656c", 1)
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(1_000, [], [pay(who, token)], token),
  )
}

test shield_refuses_early_key() fail {
  run(
    Some(sample()),
    ByKey,
    opened(100, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_early_preimage() fail {
  run(
    Some(sample()),
    ByPreimage(preimage),
    opened(100, [], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_wrong_preimage() fail {
  run(
    Some(sample()),
    ByPreimage("nope"),
    opened(1_000, [], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_unsigned() fail {
  run(
    Some(sample()),
    ByKey,
    opened(1_000, [], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_other_key() fail {
  run(
    Some(sample()),
    ByKey,
    opened(1_000, [other], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_missing_datum() fail {
  run(None, ByKey, opened(1_000, [who], [pay(who, ada(locked))], ada(locked)))
}

test shield_refuses_empty_preimage() fail {
  run(
    Some(sample()),
    ByPreimage(""),
    opened(1_000, [], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_empty_family() fail {
  let base = sample()
  run(
    Some(Envelope { ..base, family: #"" }),
    ByKey,
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_wrong_issuer() fail {
  let base = sample()
  run(
    Some(Envelope { ..base, issuer: other }),
    ByKey,
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_version_zero() fail {
  let base = sample()
  run(
    Some(Envelope { ..base, version: 0 }),
    ByKey,
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}

test shield_refuses_other_authorizer() fail {
  shield.spend(
    VerificationKey(other),
    Some(sample()),
    ByKey,
    own_ref(),
    opened(1_000, [who], [pay(who, ada(locked))], ada(locked)),
  )
}
