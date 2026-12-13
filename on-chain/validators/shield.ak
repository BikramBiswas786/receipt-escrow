use aiken/collection/list
use aiken/crypto.{VerificationKeyHash, keccak_256}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, VerificationKey}
use cardano/transaction.{OutputReference, Transaction, placeholder}
use contracts_library/authorization.{is_authorized}

/// The migration envelope. The profile is the family, the issuer, and the
/// version. All three are parameters of the script, and the datum must match
/// them. The claim itself is still a Keccak-256 commitment, so the value is
/// not named after today's signature scheme.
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

validator shield(
  authorizer: Credential,
  family: ByteArray,
  issuer: VerificationKeyHash,
  version: Int,
) {
  spend(datum: Option<Envelope>, redeemer: Claim, _input: OutputReference, tx: Transaction) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
    let profile =
      and {
        lock.family == family,
        lock.issuer == issuer,
        lock.version == version,
      }
    let open = start >= lock.unlock_after
    let path =
      when redeemer is {
        ByKey ->
          and {
            list.has(extra_signatories, lock.beneficiary),
            is_authorized(authorizer, extra_signatories, withdrawals),
          }
        ByPreimage(preimage) -> keccak_256(preimage) == lock.claim_hash
      }
    and { profile, open, path }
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

fn opened(start: Int, signers: List<VerificationKeyHash>) -> Transaction {
  Transaction {
    ..placeholder,
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
    extra_signatories: signers,
  }
}

fn mock_ref() -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: 0,
  }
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
  shield.spend(VerificationKey(who), family, who, 1, datum, redeemer, mock_ref(), tx)
}

test shield_opens_by_key() {
  run(Some(sample()), ByKey, opened(1_000, [who]))
}

test shield_opens_by_preimage() {
  run(Some(sample()), ByPreimage(preimage), opened(1_000, []))
}

test shield_refuses_early_key() fail {
  run(Some(sample()), ByKey, opened(100, [who]))
}

test shield_refuses_early_preimage() fail {
  run(Some(sample()), ByPreimage(preimage), opened(100, []))
}

test shield_refuses_wrong_preimage() fail {
  run(Some(sample()), ByPreimage("nope"), opened(1_000, []))
}

test shield_refuses_unsigned() fail {
  run(Some(sample()), ByKey, opened(1_000, []))
}

test shield_refuses_other_key() fail {
  run(Some(sample()), ByKey, opened(1_000, [other]))
}

test shield_refuses_missing_datum() fail {
  run(None, ByKey, opened(1_000, [who]))
}

test shield_refuses_empty_preimage() fail {
  run(Some(sample()), ByPreimage(""), opened(1_000, []))
}

test shield_refuses_wrong_family() fail {
  let base = sample()
  run(
    Some(Envelope { ..base, family: #"dead" }),
    ByKey,
    opened(1_000, [who]),
  )
}

test shield_refuses_wrong_issuer() fail {
  let base = sample()
  run(
    Some(Envelope { ..base, issuer: other }),
    ByKey,
    opened(1_000, [who]),
  )
}

test shield_refuses_wrong_version() fail {
  let base = sample()
  run(Some(Envelope { ..base, version: 2 }), ByKey, opened(1_000, [who]))
}

test shield_refuses_other_authorizer() fail {
  shield.spend(
    VerificationKey(other),
    family,
    who,
    1,
    Some(sample()),
    ByKey,
    mock_ref(),
    opened(1_000, [who]),
  )
}
