# Cross-chain

Cardano preprod is the live vault. Midnight is a separate ledger. The link is a hash of public bytes. There is no bridge and no shared spent-mask.

## Half quantum

The chains have not upgraded. The authorization that crosses is hash-based.

| Side | Hash | What it stores |
| --- | --- | --- |
| Cardano continuity | blake2b-256 | The Q-VITRN profile bytes, and `blake2b` of an ML-DSA-65 public key |
| Midnight `attestKeel` | keccak-256 | The Keel recovery digest, and `keccak(vaultId \|\| digest)` |

```bash
cd off-chain && node scripts/half-quantum.mjs
```

A Keel signature does not open a Q-VITRN account. A Q-VITRN receipt does not spend the vault.

## What is live

Script `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201` on preprod. Sixteen leaves. The recover digest is tag `0x00`, chain id `0`, a script credential, lovelace, POSIX start, and the leaf index. The older four-leaf vault `76937032…` is still unspent.

The EVM keccak plugin and the BLAKE2b-on-EVM tests are in [archive/evm/](../archive/evm/). They are not deployed and they are not this product.

## What is still not true

- Midnight does not verify the Winternitz walk.
- The Compact proof is an elliptic-curve zk-SNARK.
- There is no on-chain lattice check.
- Nothing here is mainnet.
