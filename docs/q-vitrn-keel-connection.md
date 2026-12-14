# Q-VITRN ↔ Keel connection

Keel (this repo, Cardano Preprod) and Q-VITRN (Midnight Preview) are separate systems. This document records the analysis and the one-way bind that already exists on `feat/grant-readiness`.

## Q-VITRN status (from public review repo)

Source: [BikramBiswas786/qvitrn-mode1](https://github.com/BikramBiswas786/qvitrn-mode1)

- Mode 1 contract `f125cd8d…` on Midnight Preview: every spend requires a Keccak-256 secret preimage plus an Ed25519 signature inside one Compact circuit.
- The Compact proof is an elliptic-curve zk-SNARK. The spend is therefore not post-quantum end to end.
- hybrid-6 is deployed at `58cd0ce8382a5deec409cd81c26ca4162ac7567d0b2fb4dc87ae9e0011c342df`.
- Preprod is not ready according to the project's own status. No Cardano deployment of the Compact circuit exists, and Compact cannot be dropped onto Plutus without a rewrite.
- ML-DSA-65 is used off-chain in Q-VITRN for custody sealing; the on-chain gate remains the hybrid hash + Ed25519.

## What this branch does

On Cardano Preprod:

- Firewall v2 script `6a952eb4…` is deployed (hashed deadline, chain-id domain separation, 16-leaf Merkle).
- Continuity script `cb1fa709…` stores:
  - `blake2b` of an ML-DSA-65 public key (generated and signed by `off-chain/scripts/pq.mjs`).
  - `blake2b` of the string `qvitrn-hybrid-6:58cd0ce8…`.
- The continuity UTxO can be spent only in a transaction that also spends the named firewall script.
- Evidence is in `evidence/firewall-v2-preprod.json` (probe deploy, probe recover, hold+bind).

This is a binding, not a bridge. It lets a Cardano treasury point at a specific Midnight hybrid profile and at a lattice custody key without moving Midnight state or claiming an on-chain lattice verifier.

## Why this is useful for funding

- Catalyst / Intersect: hardware-backed (PKCS#11 / SoftHSM tested) dead-man recovery whose silent path is hash-based post-quantum.
- Midnight Foundation: a documented cross-ledger continuity commitment that already references a live Preview contract.
- Neither claim requires porting Compact to Cardano or asserting that the ledgers themselves are quantum-safe.

## What remains

- A Midnight-side check that the Cardano continuity commitment matches the expected profile (not built).
- A real Preprod deployment of Q-VITRN if that network becomes available (not claimed).
- Hardware module (not SoftHSM) for the PKCS#11 path (funded next step).

No seeds, wallet secrets, or local-secrets are in this repository.
