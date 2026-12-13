# Shield

The shield is Keel's entry validator. It is `on-chain/validators/shield.ak`.

## Parameters

Applied at compile time. A different profile is a different script address.

| Parameter | Preprod value |
| --- | --- |
| `authorizer` | the project payment key, as a verification-key credential |
| `family` | `6b65656c`, the bytes of `keel` |
| `issuer` | that same payment key hash |
| `version` | `1` |

## Datum

Constructor 0, six fields: `family`, `issuer`, `version`, `claim_hash`, `beneficiary`, `unlock_after`.

`claim_hash` is Keccak-256 of the preimage. `unlock_after` is POSIX milliseconds.

## Spend

The datum's family, issuer, and version must equal the parameters. Then the same two paths as the seal:

- `ByKey`: validity starts at or after `unlock_after`, the beneficiary signs, and ContractsLibrary `is_authorized` accepts the authorizer.
- `ByPreimage`: the same time check, and `keccak_256(preimage)` equals `claim_hash`. No beneficiary signature.

## What this is the Cardano form of

A hash-locked asset profile refuses the wrong family, the wrong issuer, and the wrong version before it looks at the claim. That is the shield. Replay of a spent output is the ledger's job: an output can be spent once. This validator does not also keep a sequence number, and it does not pretend to.

## What it is not

Not an on-chain ML-DSA verification. Not a minting policy for a fungible token. Not a copy of a contract from another chain. The Midnight Preview work that uses the same profile shape is a different ledger, a different language, and is not this submission's evidence.
