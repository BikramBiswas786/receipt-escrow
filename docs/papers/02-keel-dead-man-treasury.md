# Keel: A Hash-Based Dead Man's Treasury on Cardano Preprod

**Status:** Preprod only. Not mainnet. Not an on-chain lattice verifier.  
**Date:** 18 December 2026.

## Abstract

Keel is a Plutus V3 validator that holds a vault until a silence window ends, then allows recovery by a single Winternitz one-time leaf. The hot path is an Ed25519 authorizer that can withdraw before the deadline. The cold path is a hash-based Winternitz signature over a digest that binds the beneficiary, the amount, the validity start, and the leaf index. An off-chain ML-DSA-65 public key is committed by its Blake2b-256 hash; the chain never verifies the lattice signature.

The design is a dead man's treasury in the narrow sense that a vault can be opened after a published silence without the hot key, using a one-time hash key that must not be reused. It is not a quantum-safe ledger and not a FIPS 140-3 module.

## 1. The firewall validator

The firewall script accepts four actions:

- **Heartbeat.** Before the deadline, the authorizer reveals the current heartbeat tip and installs the next tip and the next silence commit. The vault stays at the script.
- **Withdraw.** Before the deadline, the authorizer signature moves the exact value to the beneficiary.
- **Recover.** After the deadline, a single unused Winternitz leaf whose public key is in the Merkle root can open the vault to the beneficiary. The digest is Blake2b-256 of a fixed prefix, the beneficiary credential, the lovelace amount, the validity-range start, and the leaf index.
- **Reset.** After the deadline, a leaf can install a new heartbeat tip and a new silence window, and the used-mask bit for that leaf is set.

The silence commit is Blake2b-256 of an 8-byte big-endian deadline concatenated with a 32-byte salt. The salt is not on the chain until the spend.

## 2. The continuity lock and its closure

An earlier companion script, `continuity.ak`, required only that a firewall input be spent in the same transaction and that the caller supply preimages of two Blake2b commits (an ML-DSA public key and a Q-VITRN profile string). It did not require the owner key. Three outputs totalling 63 tADA sat at that script. On 18 December 2026 those outputs were spent in transaction `d35a603da1c8e888cdc60aac4001fd2070bc1bac20e7b0a6d6fb68f3fdf735cb` by spending the hold firewall this wallet already authorized, in the same transaction. The continuity address is now empty.

A replacement script, `continuity_owned.ak`, requires the owner key in addition to the firewall spend and the preimage checks. It is source-only and has not been deployed. The deploy script no longer writes new outputs to the old open script.

## 3. What is and is not claimed

- The Winternitz leaf is a one-time hash key. RFC 8391 (XMSS) and NIST SP 800-208 describe why a one-time hash key is unsafe if its secret is published before the reveal, and why reuse is fatal. Keel enforces the used-mask on chain for the leaf index; it does not enforce that the operator never published the seed.
- Cardano CIP-0206 (post-quantum signatures) is a proposal, not live. Keel does not use it.
- The ML-DSA-65 key is generated and signed off chain with `@noble/post-quantum`. The chain stores only the Blake2b commit. A verifier that checked the lattice signature would be a different contract.
- The software signer is labeled "software". Production mode refuses it. SoftHSM 2.6.1 performed an Ed25519 `C_Sign` (`EDDSA`, 64 bytes) and OpenSSL verified it outside the module. The private key is never extractable. SoftHSM is a software token. This is not an HSM and not a FIPS 140-3 certification.
- A leaf counter persisted outside the process refuses a rolled-back count. Signing scripts that set `KEEL_SIGNER_STATE` advance it. A failed note does not.

## 4. The 25 tADA vault and the other firewall output

The original 25 tADA vault at script `76937032…` and one 21 tADA firewall output whose authorizer is a different key were left in place. This wallet is not their authorizer. Moving them would require that key or a published Winternitz secret after their silence ends.

## 5. References

- RFC 8391, XMSS: eXtended Merkle Signature Scheme.
- NIST SP 800-208, Recommendation for Stateful Hash-Based Signature Schemes.
- FIPS 205, SLH-DSA (stateless hash-based).
- Evidence: `evidence/firewall-v2-preprod.json`, `evidence/continuity-sweep.json`, `evidence/continuity-report.json` in BikramBiswas786/receipt-escrow.
