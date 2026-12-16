# WOTS vault

This file is the 1-byte cost probe. It is not the treasury firewall. A one-byte message cannot bind a recipient, an amount, or a validity bound. The script that does is [firewall.md](firewall.md): 32-byte blake2b-256, four leaves, a heartbeat, and a fee sponsor.

`archive/on-chain/validators/wots_vault.ak` and `archive/on-chain/lib/wots.ak`. Not on the active Aiken path.

A Winternitz one-time signature with w = 16. The message is one byte. Two 4-bit digits plus a two-digit checksum make four chains. Each public-key element is keccak_256 applied 15 times to a secret. A signature reveals the intermediate value for each digit. Verification hashes the rest of the way.

This path does not use Ed25519 for the claim. The ledger still requires some key to pay the fee. That key is not the vault's authority.

## Datum

Constructor 0: `wots_pk` (four 32-byte chain ends), `beneficiary` (a credential), `unlock_after` (POSIX ms), `require_script` (bool).

When `require_script` is true, `beneficiary` must be a script hash and the spend must pay that script. A classical verification-key output is refused. That is the chaining rule: the release does not land on an Ed25519 address.

## Spend

- Validity starts at or after `unlock_after`.
- `wots.verify` accepts the signature for the message byte.
- The script input's lovelace and tokens are paid to the beneficiary credential.

## Checks

| Check | Rule |
| --- | --- |
| `wots_accepts_valid_signature` | four chains, right message |
| `wots_refuses_wrong_message` | same signature, other byte |
| `wots_refuses_short_signature` | not four elements |
| `wots_refuses_tampered_signature` | one chain replaced |
| `wots_vault_opens_to_script` | valid signature, pays the script |
| `wots_vault_refuses_classical_output` | pays a verification key |
| `wots_vault_refuses_bad_signature` | signature for a different byte |
| `wots_vault_refuses_early` | before the deadline |

## Limits

One-time. Reusing a signature leaks the remaining chain and can forge a higher digit. Full NIST ML-DSA is not verified here; four keccak chains on one byte are not a 128-bit lattice signature. The parameter is small so the script fits Plutus limits. A production message would cover more bytes and cost more execution units.

## CLI

```bash
node off-chain/scripts/keel.mjs keygen
node off-chain/scripts/keel.mjs sign 165 <sk0> <sk1> <sk2> <sk3>
node off-chain/scripts/keel.mjs verify 165 <pk...> <sig...>
```

`165` is `0xA5`. Secrets stay out of the repository.
