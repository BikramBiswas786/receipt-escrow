# Cross-chain sketches

These files exist so the repository does not pretend a Cardano dead-man switch is already a three-chain post-quantum system.

## What is live

Cardano preprod only. The firewall, the heartbeat, and the recovery in [firewall.md](firewall.md). Hash is blake2b-256. The 32-byte digest binds the beneficiary, the lovelace, the validity start, and the leaf index.

## What the sketches are

| File | Status |
| --- | --- |
| `evm/KeelFirewall.sol` | Unaudited Solidity. Uses keccak256. Does not verify a Cardano signature. Not an EIP-8141 frame. |
| `midnight/keel_heartbeat.compact` | Design sketch. Not compiled. Not deployed. Does not sync a leaf mask with Cardano. |
| `off-chain/scripts/crosschain-vector.mjs` | Prints both digests of the same payload. They differ. |

Run the vector from `off-chain/`:

```bash
node scripts/crosschain-vector.mjs
```

It prints no seed.

## What Layer-1 upgrades do not do

A post-quantum signature on a base layer does not, by itself, do three jobs:

- stop a hot key from being used while the operators are still alive, and open a different path after they go silent
- stop a one-time hash leaf from being reused after a backup restore
- migrate a legacy account without a public link between the old key and the new one

Those are real gaps. Keel currently covers the first on Cardano preprod, for one chain, with a public silence deadline. It does not cover the other two, and it does not cover them on Ethereum or Midnight.

## Roadmap facts, December 2026

These are other projects' plans. None of them makes this repository post-quantum.

- Ethereum: the Foundation's PQAI pages target H1 2027. Hegotá is favoured for Q1 2027 and is not on mainnet. Frame transactions are a protocol feature (EIP-8141), not a Solidity file in this repo. Final Hegotá scope was still ahead of ACDE #251 on 17 December 2026. Source: [pq.ethereum.org/plan](https://pq.ethereum.org/plan/).
- Cardano: "verify old, sign new" is a proposal. No cutoff date. CIP-0197 is a ZK-signature proposal for HD wallets, not this firewall. Cardano mainnet is not post-quantum.
- Midnight: Nightstream is post-quantum proving research. It is not wired to Keel. Midnight's own note says today's signatures are still classical.

## What would have to be true for parity

1. One hash on every chain. Cardano used blake2b because a keccak WOTS did not fit the Plutus cap. EVM keccak and Cardano blake2b are not the same signature.
2. One digest layout. The Cardano layout is tag, credential, lovelace, start, index. The Solidity sketch does not use it.
3. One used-mask, updated by a bridge this repository does not have.
4. A compiled Midnight circuit, which this repository does not have.

Until those exist, do not say one Shamir ceremony governs a Cardano address and an Ethereum vault.
