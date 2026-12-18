# Q-VITRN: A Hybrid Asset and Token Standard on Midnight

**Status:** Preview and Preprod only. Not mainnet. Not an accepted Midnight Improvement Proposal.  
**Author:** Bikram Biswas, with implementation assistance.  
**Date:** 18 December 2026.

## Abstract

Q-VITRN is a family of Compact circuits that bind an asset or token balance to a Keccak-256 preimage of a secret and an Ed25519 signature over a declared intent. The Compact proof that attests the circuit is an elliptic-curve zk-SNARK. The design is therefore hybrid: a hash preimage plus an elliptic-curve signature, not a lattice-based end-to-end post-quantum construction. MIP #462, which describes the profile, remains open and has not been accepted.

The standard separates profiles. Each profile (token-1, nft-1, sft-et-1, fungible-1, nft-auth-1, governance-1, and the hybrid series) has its own contract, its own key derivation, and its own ledger maps. A key commitment computed for one contract does not open another.

## 1. What the standard actually checks

A register call requires four public values and one witness:

- the account name,
- the key hash the caller claims,
- an Ed25519 signature over a message that includes the contract address, the account, and the key hash,
- the Ed25519 public key that must match the key pinned in the constructor for the minter or registrar.

The circuit then checks that the witness secret, hashed with the contract address and the account, equals the claimed key hash, and that the signature verifies under the supplied public key. Only after those checks does it write the key into the ledger map.

Issue, transfer, burn, mint, grant, and lock follow the same pattern: the caller must open the account key with the secret, the previous state hash must match, the nonce must be the expected value, and arithmetic must not overflow or underflow. A failed check leaves the prior state unchanged.

## 2. Profiles that have been indexed

On Midnight Preview the following contracts were deployed and exercised:

- token-1 at `af84a5e8…` (a side probe on a fresh contract indexed a burn),
- NFT-1 at `915fdc5d…`,
- SFT/ET at `33d10e68…`,
- Mode 1 at `f125cd8d…`,
- hybrid-6 at `58cd0ce8…` (locked).

On Midnight Preprod, run 49734027026 indexed:

- token-1 `b1a55cdb…` burn at block 3862708,
- nft-1 `eafe1b44…` createCollection at block 3862720,
- sft-et-1 `2956a31a…` mintLot at block 3862736,
- fungible-1 `acd5bc20…` burn at block 3862754,
- nft-auth-1 `74c7bd3e…` grant at block 3862769,
- governance-1 `2b463b81…` lock at block 3862781.

Hybrid-7 on Preprod (`4118b4ae…`) replaced its three verifier keys at block 3844589 and rolled them back at block 3844616. Holder data was untouched both times.

## 3. What was fixed in source after the peer review

The December 2026 review identified that register on token-1, nft-1 and sft-et-1 checked only that the caller knew a secret they had chosen, so a stranger who registered first could own minting. The source now pins the minter’s Ed25519 key in the constructor and checks it on register. The same three circuits, and fungible-1, nft-auth-1 and governance-1, now compare the caller’s chain word against a network name stored at construction, instead of a hard-coded literal or an unread field.

These source changes are not yet deployed. The live Preprod copies remain the versions that were indexed in run 49734027026.

## 4. Limits

- The Compact proof is an elliptic-curve zk-SNARK. It is not ML-DSA and not a lattice proof.
- The design is not end-to-end post-quantum.
- MIP #462 is open, not accepted.
- No mainnet deployment has been performed or authorized.
- A single maintenance key remains on most profiles. PROFILE-MATRIX.md states an immutable empty committee for hybrid-5 and hybrid-6 on Preview; that property does not hold on the Preprod copies.
- Hybrid-7’s three verifier keys were generated in one script run. They are not evidence of three separate operators.

## 5. References

- Compact language and the Midnight ledger (public documentation).
- MIP #462 draft in the qvitrn-mode1 repository.
- Evidence files under `evidence/` in BikramBiswas786/qvitrn-mode1, including `preprod-suite.json` and `preprod-hybrid7.json`.
