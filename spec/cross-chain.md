# Cross-chain

Cardano preprod is the live vault. The EVM file is a verifier for that signature, executed in Foundry, not a deployment. Midnight is a separate ledger. None of this is a post-quantum product, an EIP-8141 frame, or a bridge.

## What is live

Cardano preprod only. Hash is blake2b-256. The recover digest is tag `0x00`, a script credential (`0x01` plus the 28-byte hash), lovelace, POSIX start, and the leaf index. Four leaves. Spec: [firewall.md](firewall.md).

## What was run

`forge test` from this repository, Foundry 1.10.1, solc 0.8.28:

| Check | Result |
| --- | --- |
| BLAKE2b-256 of `""`, `"abc"`, a 128-byte block, and a 200-byte message | Match `@noble/hashes/blake2b` |
| Aiken `demo_signature` walked to `demo_pubkey`'s key id | Pass, about 4.2M gas |
| `firewall-lib` recover signature, leaf 0, `[sibling, uncle]` | `verifyRecover` true |
| Amount plus one lovelace | Rejected |
| Sibling and uncle swapped | Rejected |
| Second `recover` of leaf 0 | Rejected, mask stays `1` |

The vector is `off-chain/scripts/parity-vector.mjs`. It writes [../evm/ParityVector.sol](../evm/ParityVector.sol) from the same library the preprod CLI uses. The master in that script is `blake2b("keel-parity-test-master")`. It is not the preprod vault.

```bash
cd off-chain && node scripts/parity-vector.mjs
forge test
```

`sameSignature` in `off-chain/scripts/crosschain-vector.mjs` means this cryptographic check. It does not mean one ceremony already spends both chains.

## What is still not true

- The contract is not deployed. Nothing on Ethereum holds the 25 tADA.
- `start` is Cardano POSIX milliseconds. It is not compared to `block.timestamp`.
- The signed integer is lovelace in the digest. On this contract the same integer is wei.
- The preprod used-mask is not this contract's `usedMask`. There is no bridge. A backup restore on one chain does not burn the leaf on the other.
- A domain tag of `0x0002` hashes to a different digest (`domainSeparatedDigestMatches: false` in the vector script). Partitioning leaves by chain would stop replay by making the signatures different. It would not be the same signature, and it would change the live 4-leaf script. That change was not made.
- Keccak of the same payload is still a different digest. The 1-byte probe in [wots.md](wots.md) is that older hash. It is not this verifier.

## Midnight

`midnight/keel_heartbeat.compact` compiled with Compact 0.37.0 (language 0.29.0). The generated interface is `midnight/compiled/contract/index.d.ts`. Proving keys were produced and are not committed (`provePrivateHeartbeat.prover` is about 11 MB).

The circuit does not verify a Winternitz signature and it does not read the Cardano datum. `noteLeaf` sets one of four Booleans on Midnight's own ledger. Nightstream is not wired in.

## Roadmap facts, December 2026

These are other projects' plans. None of them makes this repository post-quantum.

- Ethereum: the Foundation's PQAI pages target H1 2027. Hegotá is favoured for Q1 2027 and is not on mainnet. Frame transactions are a protocol feature (EIP-8141), not a Solidity file in this repo. Final Hegotá scope was still ahead of ACDE #251 on 17 December 2026. Source: [pq.ethereum.org/plan](https://pq.ethereum.org/plan/).
- Cardano: "verify old, sign new" is a proposal. No cutoff date. CIP-0197 is a ZK-signature proposal for HD wallets, not this firewall. Cardano mainnet is not post-quantum.
- Midnight: Nightstream is post-quantum proving research. It is not wired to Keel. Midnight's own note says today's signatures are still classical.
