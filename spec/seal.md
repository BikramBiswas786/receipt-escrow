# Keel specification

Keel locks value at a script address until a time, and names the claim with a hash.

## Datum

A record, constructor 0, three fields.

| Field | Type | Meaning |
| --- | --- | --- |
| `claim_hash` | 32 bytes | Keccak-256 of the claim preimage |
| `beneficiary` | verification key hash | the Cardano key that may use the `ByKey` path |
| `unlock_after` | integer | POSIX milliseconds. A spend whose validity starts earlier is refused |

## Parameter

`authorizer: Credential`. Applied when the script is compiled. On preprod it is the project payment key, constructor 0 around that key hash. A different authorizer is a different script address. ContractsLibrary `is_authorized` is called as published. It is not forked.

## Redeemers

`ByKey`. All of the following.

- Validity lower bound is finite and at least `unlock_after`.
- `beneficiary` is in `extra_signatories`.
- `is_authorized(authorizer, extra_signatories, withdrawals)` holds.
- The script input's value is paid to `beneficiary`, by the same rule as the shield.

`ByPreimage(bytes)`. All of the following.

- The same time check.
- `keccak_256(bytes) == claim_hash`.
- The same payout. The preimage does not ask for the beneficiary key, and it does not choose the destination.

The fee-paying transaction still needs some key, because the ledger does. The script does not require that key on this path.

## Accept

| Id | Rule |
| --- | --- |
| C1 | `ByKey` at or after `unlock_after`, beneficiary signed, authorizer accepted, value paid to the beneficiary |
| C2 | `ByPreimage` at or after `unlock_after`, digest equals `claim_hash`, value paid to the beneficiary |

## Refuse

| Id | Rule |
| --- | --- |
| R1 | `ByKey` before `unlock_after` |
| R2 | `ByPreimage` before `unlock_after`, even with the right bytes |
| R3 | digest does not equal `claim_hash` |
| R4 | `ByKey` and the beneficiary did not sign |
| R5 | `ByKey` and a different key signed |
| R6 | the output has no datum |
| R7 | the preimage is empty, unless that empty string was actually committed |
| R8 | `ByPreimage` pays a different address |

Each row is one check in `on-chain/validators/seal.ak`. `just test-on-chain` is the run.

## What the script does not do

It pays the beneficiary named in the datum. It does not let the spender choose another address. It does not stream, and it does not keep a continuing datum. The whole output is spent.

It does not check a second signature scheme. Keccak-256 is a commitment. It is not ML-DSA, and it is not a substitute for the ledger's Ed25519 witnesses. The key path remains Ed25519.
