# Shield

The shield was an early Keel envelope. Source is now `archive/on-chain/validators/shield.ak`. It is not on the active Aiken path.

## Parameter

One. `authorizer: Credential`, applied at compile time. A different authorizer is a different script. Family, issuer, and version are not parameters. Putting them in the parameter was minting a new script hash for every label, and a reference script could not be shared. This script is shared by every lock under the same authorizer.

On preprod the authorizer is the project payment key, constructor 0.

## Datum

Constructor 0, six fields: `family`, `issuer`, `version`, `claim_hash`, `beneficiary`, `unlock_after`.

`family` must be non-empty. It is a label. A different non-empty family does not change the script and is not a refusal. `version` must be at least 1. When the authorizer is a verification key, `issuer` must be that key. `claim_hash` is Keccak-256 of the preimage. `unlock_after` is POSIX milliseconds.

## Spend

All of the following.

- The profile checks above.
- Validity starts at or after `unlock_after`.
- The script input's lovelace, and every non-ada token on it, is paid to outputs whose payment credential is `beneficiary`. Extra lovelace is allowed. A stake credential on that address is ignored. Paying anyone else, paying too little, or keeping a token fails.

Then one path:

- `ByKey`: the beneficiary signs, and ContractsLibrary `is_authorized` accepts the authorizer.
- `ByPreimage`: `keccak_256(preimage)` equals `claim_hash`. No signature. The destination is still the beneficiary. Revealing the preimage in the mempool does not let a copier choose a new output.

## What it is not

Not an on-chain ML-DSA verification. The `ByKey` path is Ed25519. After the date, forging that key spends the output to the beneficiary address, which the forger then controls. The hash path does not close the key path. Not a minting policy. Not a fee. Not a copy of a contract from another chain.
