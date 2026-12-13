use aiken/collection/list
use aiken/crypto.{VerificationKeyHash}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, VerificationKey}
use cardano/transaction.{OutputReference, Transaction, placeholder}
use contracts_library/authorization.{is_authorized}

/// A locked receipt. The beneficiary may take it only after `unlock_after`
/// (POSIX milliseconds) and only if the authorizer credential is satisfied.
pub type Receipt {
  beneficiary: VerificationKeyHash,
  unlock_after: Int,
}

/// Spending validator. The authorizer is a parameter so the same script can
/// sit behind a key, or behind another script, through ContractsLibrary.
validator receipt(authorizer: Credential) {
  spend(datum: Option<Receipt>, _redeemer: Data, _input: OutputReference, tx: Transaction) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
    and {
      start >= lock.unlock_after,
      list.has(extra_signatories, lock.beneficiary),
      is_authorized(authorizer, extra_signatories, withdrawals),
    }
  }

  else(_) {
    fail
  }
}

const who: VerificationKeyHash =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

fn opened(start: Int) -> Transaction {
  Transaction {
    ..placeholder,
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
    extra_signatories: [who],
  }
}

fn mock_ref() -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: 0,
  }
}

test receipt_opens_after_deadline() {
  receipt.spend(
    VerificationKey(who),
    Some(Receipt { beneficiary: who, unlock_after: 1_000 }),
    "",
    mock_ref(),
    opened(1_000),
  )
}

test receipt_refuses_early() fail {
  receipt.spend(
    VerificationKey(who),
    Some(Receipt { beneficiary: who, unlock_after: 1_000 }),
    "",
    mock_ref(),
    opened(100),
  )
}
