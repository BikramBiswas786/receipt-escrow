# Cross-chain

Cardano preprod is the live vault. The EVM files are Foundry verifiers, not a deployment. Midnight is a separate ledger. None of this is a post-quantum product, an EIP-8141 frame, or a bridge. A signature for chain 0 does not verify on chain 1, and a BLAKE2b signature does not verify on the keccak verifier.

## What is live

Cardano preprod only. Hash is blake2b-256. Script `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4`. That deployed script is the older one: four leaves, the deadline in the datum, no chain id in the digest. Spec: [firewall.md](firewall.md).

Source script `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201` is deployed on preprod. Its recover digest is tag `0x00`, chain id `0`, a script credential (`0x01` plus the 28-byte hash), lovelace, POSIX start, and the leaf index. Sixteen leaves, four siblings. The older four-leaf vault `76937032…` is still unspent.

## What was run

`forge test` from this repository, Foundry 1.10.1, solc 0.8.28. Nineteen tests passed: five BLAKE2b vectors, ten firewall tests, and four keccak verifier tests.

| Check | Result |
| --- | --- |
| BLAKE2b-256 of `""`, `"abc"`, a 128-byte block, and a 200-byte message | Match the known digests |
| `hash32` / `hashPair` | Match `digest` of the same bytes |
| Aiken `demo_signature` walked to `demo_pubkey`'s key id | Pass |
| Chain-1 `firewall-lib` recover signature, leaf 0, four siblings | `verifyRecover` true |
| Chain-0 signature over the same amount, start, and index | Rejected |
| Amount plus one | Rejected |
| First sibling damaged | Rejected |
| Second `recover` of leaf 0 | Rejected, mask stays `1` |
| `block.timestamp` past `start/1000 + 1 hour` | Rejected, mask stays `0` |
| `coldVerifier` pointed at a test contract | The test contract is called. It is not ML-DSA |
| One BLAKE2b `recover` | 3,931,982 gas |
| Keccak `verifyRecover` | 141,288 gas |
| Keccak routed `recover` (staticcall plus payout) | 234,622 gas |

The keccak rows are `evm/KeccakWotsVerifier.sol` behind `coldVerifier`. Same 67 chains and w = 16. The hash is the `keccak256` opcode, so a BLAKE2b signature fails that verifier. The router does not check the external root against its own `recoveryRoot`. Neither contract is deployed.

The vector is `off-chain/scripts/parity-vector.mjs`. It writes [../evm/ParityVector.sol](../evm/ParityVector.sol). The master in that script is `blake2b("keel-parity-test-master")`. It is not the preprod vault. The keccak test signs inside Foundry from `keccak256("keel-keccak-wots" || chain index)`. That key is not a vault.

```bash
cd off-chain && node scripts/parity-vector.mjs && node scripts/crosschain-vector.mjs
forge test
```

`sameSignature` in `off-chain/scripts/crosschain-vector.mjs` is false. `replayableAcrossChains` is false. The walk is the same algorithm. The digest is not.

## Keel to Q-VITRN

The link is a hash of public bytes, not a bridge. `evidence/keel-qvitrn-flow.json` is the descriptor. Cardano continuity stores `blake2b-256` of those bytes. Q-VITRN stores `keccak-256` of the same bytes. The two digests are different on purpose: each chain uses its native hash.

| | |
| --- | --- |
| Continuity | `addr_test1wr93lfcfcmakznaf8vjr43ms5tp44nwhzps3nrdjch97uysfwuul6` |
| Bind tx | [`5772a318…`](https://preprod.cardanoscan.io/transaction/5772a318147716b7cd0acb772dfc26656b8328d3ff21b16089a1f085366de38e) |
| BLAKE2b commit | `fb5204d65d1e0b197dad687ba8edf911f1d925d21fced8eb04dfcc4bf2bda0cb` |
| Keccak commit | `9f190f7e56009acfa158dc1b696da9472e537e2b8ddf472baea99df375d4d6c5` |
| Suite | Q-VITRN Preprod run 49734027026 |

```bash
cd off-chain && node scripts/qvitrn-flow.mjs
```

The continuity output does not spend the firewall and does not move a Midnight balance. A Keel signature does not open a Q-VITRN account. A Q-VITRN receipt does not spend this vault. There is no shared used-mask. The ML-DSA field on this output is the hash of the public string `keel-qvitrn-flow-v1-no-lattice-key`. It is not a lattice key.

## What is still not true

- The contract is not deployed. Nothing on Ethereum holds the 25 tADA.
- On chain 1 the signed integer is wei and `start` is checked against `block.timestamp`. On the source Cardano script the integer is lovelace and the chain byte is 0. The numbers are not interchangeable.
- The preprod used-mask is not this contract's `usedMask`. There is no bridge.
- Keccak of the chain-1 payload is a different digest from BLAKE2b of those same bytes. `KeccakWotsVerifier` checks the keccak digest. It does not verify the preprod vault.
- The isolated keccak check measured 141,288 gas. The routed recover measured 234,622 gas. That is the Foundry number, not a mainnet quote. No ZK verifier was added.
- The live preprod script was not rebuilt, so none of the source digest changes apply to the 25 tADA output.

## Midnight

`midnight/keel_heartbeat.compact` compiled with Compact 0.37.0 (language 0.29.0). The generated interface is `midnight/compiled/contract/index.d.ts`. Proving keys were produced and are not committed (`provePrivateHeartbeat.prover` is about 11 MB).

The circuit does not verify a Winternitz signature and it does not read the Cardano datum. `noteLeaf` sets one of four Booleans on Midnight's own ledger. Nightstream is not wired in.

## Roadmap facts, December 2026

These are other projects' plans. None of them makes this repository post-quantum.

- Ethereum: the Foundation's PQAI pages target H1 2027. Hegotá is favoured for Q1 2027 and is not on mainnet. Frame transactions are a protocol feature (EIP-8141), not a Solidity file in this repo. Final Hegotá scope was still ahead of ACDE #251 on 17 December 2026. Source: [pq.ethereum.org/plan](https://pq.ethereum.org/plan/).
- Cardano: "verify old, sign new" is a proposal. No cutoff date. CIP-0197 is a ZK-signature proposal for HD wallets, not this firewall. Cardano mainnet is not post-quantum.
- Midnight: Nightstream is post-quantum proving research. It is not wired to Keel. Midnight's own note says today's signatures are still classical.
