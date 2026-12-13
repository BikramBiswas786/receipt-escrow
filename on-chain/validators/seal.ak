use aiken/collection/list
use aiken/crypto.{VerificationKeyHash, keccak_256}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use cardano/address.{Credential, VerificationKey, from_verification_key}
use cardano/assets.{from_lovelace}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, placeholder,
}
use contracts_library/authorization.{is_authorized}
use helpers.{releases_to}

/// A migration seal. The claim identity is a Keccak-256 commitment, not the
/// signature scheme that happens to be on the chain today. After `unlock_after`
/// the value is paid to the beneficiary named in the datum. The preimage does
/// not choose a new destination. The authorizer is a ContractsLibrary
/// credential, so the key path can sit behind a key or behind another script.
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
  spend(datum: Option<Seal>, redeemer: Claim, own_ref: OutputReference, tx: Transaction) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, .. } = tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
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
    and { open, paid, path }
  }

  else(_) {
    fail
  }
}

const who: VerificationKeyHash =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

const other: VerificationKeyHash =
  #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

const preimage: ByteArray = "migration-seal"

const locked: Int = 5_000_000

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
      address: from_verification_key(who),
      value: from_lovelace(n),
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn pay(to: VerificationKeyHash, n: Int) -> Output {
  Output {
    address: from_verification_key(to),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn opened(start: Int, signers: List<VerificationKeyHash>, to: VerificationKeyHash) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [input_of(locked)],
    outputs: [pay(to, locked)],
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
    extra_signatories: signers,
  }
}

fn sample() -> Seal {
  Seal { claim_hash: keccak_256(preimage), beneficiary: who, unlock_after: 1_000 }
}

test seal_opens_by_key_after_deadline() {
  seal.spend(VerificationKey(who), Some(sample()), ByKey, own_ref(), opened(1_000, [who], who))
}

test seal_refuses_early_key() fail {
  seal.spend(VerificationKey(who), Some(sample()), ByKey, own_ref(), opened(100, [who], who))
}

test seal_opens_by_preimage() {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(preimage),
    own_ref(),
    opened(1_000, [], who),
  )
}

test seal_refuses_preimage_redirect() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(preimage),
    own_ref(),
    opened(1_000, [], other),
  )
}

test seal_refuses_wrong_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage("not-the-preimage"),
    own_ref(),
    opened(1_000, [], who),
  )
}

test seal_refuses_unsigned_key_claim() fail {
  seal.spend(VerificationKey(who), Some(sample()), ByKey, own_ref(), opened(1_000, [], who))
}

test seal_refuses_early_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(preimage),
    own_ref(),
    opened(100, [], who),
  )
}

test seal_refuses_wrong_key() fail {
  seal.spend(VerificationKey(who), Some(sample()), ByKey, own_ref(), opened(1_000, [other], who))
}

test seal_refuses_missing_datum() fail {
  seal.spend(VerificationKey(who), None, ByKey, own_ref(), opened(1_000, [who], who))
}

test seal_refuses_empty_preimage() fail {
  seal.spend(
    VerificationKey(who),
    Some(sample()),
    ByPreimage(""),
    own_ref(),
    opened(1_000, [], who),
  )
}
