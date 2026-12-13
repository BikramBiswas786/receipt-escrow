use aiken/collection/list
use aiken/crypto.{VerificationKeyHash, keccak_256}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, VerificationKey}
use cardano/transaction.{OutputReference, Transaction, placeholder}
use contracts_library/authorization.{is_authorized}

/// A migration seal. The claim identity is a Keccak-256 commitment, not the
/// signature scheme that happens to be on the chain today. After `unlock_after`
/// the value can be taken by the current beneficiary key, or by whoever can
/// open the commitment. The authorizer is a ContractsLibrary credential, so the
/// same script can sit behind a key or behind another script.
pub type Seal {
  claim_hash: ByteArray,
  beneficiary: VerificationKeyHash,
  unlock_after: Int,
}

pub type Claim {
  ByKey
  ByPreimage(ByteArray)
}

validator seal(authorizer: Credential) {
  spend(datum: Option<Seal>, redeemer: Claim, _input: OutputReference, tx: Transaction) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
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
    open && path
  }

  else(_) {
    fail
  }
}

const who: VerificationKeyHash =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

const preimage: ByteArray = "migration-seal"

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

fn sample() -> Seal {
  Seal { claim_hash: keccak_256(preimage), beneficiary: who, unlock_after: 1_000 }
}

test seal_opens_by_key_after_deadline() {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByKey,
    mock_ref(),
    opened(1_000, [who]),
  )
}

test seal_refuses_early_key() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByKey,
    mock_ref(),
    opened(100, [who]),
  )
}

test seal_opens_by_preimage() {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(preimage),
    mock_ref(),
    opened(1_000, []),
  )
}

test seal_refuses_wrong_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage("not-the-preimage"),
    mock_ref(),
    opened(1_000, []),
  )
}

test seal_refuses_unsigned_key_claim() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByKey,
    mock_ref(),
    opened(1_000, []),
  )
}

const other: VerificationKeyHash =
  #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

test seal_refuses_early_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(preimage),
    mock_ref(),
    opened(100, []),
  )
}

test seal_refuses_wrong_key() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByKey,
    mock_ref(),
    opened(1_000, [other]),
  )
}

test seal_refuses_missing_datum() fail {
  seal.spend(VerificationKey(who), None, ByKey, mock_ref(), opened(1_000, [who]))
}

test seal_refuses_empty_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(""),
    mock_ref(),
    opened(1_000, []),
  )
}

