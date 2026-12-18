# The Quantum Migration Shield: Hash Binding Between Cardano and Midnight

**Status:** Preprod and Preview only. Not a bridge. Not mainnet.  
**Date:** 18 December 2026.

## Abstract

The shield binds a Cardano Preprod recovery digest to a Midnight contract by storing the digest and a Keccak-256 commitment on the Midnight side, and by checking a Blake2b receipt on the Cardano side. Midnight does not verify the Cardano transaction. Cardano does not verify the Midnight proof. The link is a shared hash that both sides can recompute from public data, plus, on the Midnight side when the full circuit is used, an Ed25519 signature by a named attester over a message that includes the vault, the digest, the Cardano transaction id, and the next attestation count.

## 1. What each side actually checks

**Cardano (`midnight_gate.ak`).**  
The validator requires a non-empty family, a version of at least 1, a firewall hash of 28 bytes, and that Blake2b-256 of a supplied receipt equals a committed receipt hash. It does not parse a Midnight transaction and does not check an Ed25519 or ML-DSA signature.

**Midnight (`attestKeel` in `keel_heartbeat.compact`).**  
The circuit requires:

- the vault id set in the constructor is non-empty,
- the digest and the Cardano transaction id are non-empty,
- the supplied Ed25519 public key equals the attester key set in the constructor,
- the signature verifies over Keccak-256 of the tag, the vault, the digest, the Cardano transaction id, and the next attestation count,
- only then does it write the digest, the bound, and the transaction id, and increment the counter.

An old signature over a previous count does not open a later attestation. The circuit does not walk Winternitz chains and does not spend the Cardano vault.

A smaller circuit, `attestDigest`, stores the digest and the transaction id with no signature check. It was deployed because the full Ed25519 proving key (approximately 276 MB) caused the proof server to exceed 4 GB of resident memory on the sandbox host. That deployment is explicitly not the signature-checked link.

## 2. What is now on chain

On 18 December 2026 a new Preview contract, `d4f43d2419315eab704dae64872607ef491c5be633915bdf7d525c25854a3fb2`, was deployed in transaction `00cf5311e9af72e483916870b8699631460e8ff01a22b0ccafeaa33b77d3d84cb5`. Its `attestKeel` circuit checks an Ed25519 signature over Keccak-256 of the tag, the vault, the digest, the Cardano transaction id, and the next attestation count. The call `004476116daddee9864ad9757d5157aab455d1c2e1c838f4ba0e0f7d61fe723cea` is indexed at Preview block 595687. The contract state stores the recovery digest `faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f` and the Cardano transaction id. The proof was produced on a GitHub-hosted runner because the local host kills the prover at about 2.3 GB. The verifier key that accepted the proof is the one compiled into that deploy.

The older public contract `1081b7b0…` still stores the digest with no signature check. It is not the signature-checked link.

Midnight still does not verify the Cardano transaction itself. The signature is over a digest that was rebuilt from the Cardano transaction. That is a hash binding, not a light client.

`off-chain/scripts/dual-check.mjs` does not spend and does not use a seed. It:

1. Fetches the Cardano recovery transaction from Koios.
2. Rebuilds the Winternitz digest from the beneficiary credential, the lovelace amount, the validity-range start (converted from the slot), and the leaf index in the redeemer.
3. Confirms the rebuilt digest matches the value recorded in the public evidence.
4. Asks the Midnight Preview and Preprod indexers whether a known contract stores that digest or the Keccak bound.

On 18 December 2026 the rebuilt digest was `faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f` and matched the evidence. The signature-checked contract stores that digest. `evidence/dual-check.json` records `signatureCheckedOnChain: true` and `counterInSignedMessage: true` for that contract. The older public store is still listed, and it still has no signature check.

## 3. What the shield is not

- It is not a bridge. No asset moves from Cardano to Midnight or the reverse.
- It is not a light client. Neither chain verifies the other's consensus.
- It is not an on-chain ML-DSA verifier.
- It is not end-to-end post-quantum. The Compact proof is an elliptic-curve zk-SNARK; the Cardano hot path is Ed25519; the cold path is hash-based and one-time.
- It is not mainnet.

## 4. References

- Evidence: `evidence/dual-check.json`, `evidence/usable-open.json`, `evidence/keel-attest-public.json`.
- Circuits: `midnight/keel_heartbeat.compact`, `on-chain/validators/midnight_gate.ak`.
- RFC 8391; NIST SP 800-208; Cardano CIP-0206 (proposed, not live).
