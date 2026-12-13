# Migration seal

A lock whose claim identity is a Keccak-256 commitment.

The datum is three fields:

- `claim_hash`: Keccak-256 of a preimage the locker keeps.
- `beneficiary`: the Cardano verification-key hash that can take the value today.
- `unlock_after`: POSIX milliseconds. The spend is refused before this time.

Two redeemers:

- `ByKey`. The beneficiary signs, and ContractsLibrary `is_authorized` accepts the authorizer credential. That credential is a script parameter, so the same validator can sit behind a key or behind another script.
- `ByPreimage`. The spender reveals the preimage. The script checks `keccak_256(preimage) == claim_hash`. No signature from the current key is required.

The second path is the point. Cardano spends with Ed25519 today. A later signature scheme does not have to re-issue the locked value: the commitment does not name the old key. The fee-paying transaction still needs some key, because the ledger does. The script does not.

This is not an on-chain lattice check. Compact and Aiken proofs remain elliptic-curve. The seal is the asset-side lock that survives the change.

## Tests

`just test-on-chain` covers:

- key claim after the deadline
- key claim before the deadline, refused
- preimage claim after the deadline
- wrong preimage, refused
- key claim with no signature, refused

## Preprod

The applied script (authorizer = the project wallet's payment key) is on preprod with a reference script and an inline datum. See the README for the address, the hash, and the transaction.
