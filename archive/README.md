# Archived scaffold

These files are the cardano-init locks and the 1-byte Keccak probe. They are not the treasury firewall. They stay in the repository so the preprod evidence (`e4936ea0…`, `0df998dd…`, `71103f0d…`) still has source next to it. They are not on the Aiken project path. `aiken check` from `on-chain/` does not compile them.

To type-check one again, move it back under `on-chain/validators/` or `on-chain/lib/` and restore `helpers.ak` with it. `shield.ak` and `seal.ak` import `helpers`. `wots_vault.ak` imports `wots`.

| File | What it was |
| --- | --- |
| `on-chain/validators/shield.ak` | Profile shield. Keccak-256 commitment, one script. |
| `on-chain/validators/seal.ak` | Migration seal. Same payout rule, no profile fields. |
| `on-chain/validators/giftcard.ak` | cardano-init gift card. |
| `on-chain/validators/receipt.ak` | cardano-init deadline receipt. |
| `on-chain/validators/wots_vault.ak` | 1-byte Winternitz probe. It cannot bind a transaction. |
| `on-chain/lib/wots.ak` | Keccak-256 walk for that 1-byte probe. Four chains, not 67. |
| `on-chain/lib/helpers.ak` | Test helpers used only by the shield, the seal, and the gift card. |

The live product remains `on-chain/validators/firewall.ak`, `sponsor.ak`, and `continuity.ak`.

`evm/` holds the keccak and BLAKE2b Foundry verifiers. They were a gas comparison. They are not deployed and they are not the product. `off-chain/` holds the parity scripts that fed them.
