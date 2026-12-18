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

## 2. Dual-direction check

`off-chain/scripts/dual-check.mjs` does not spend and does not use a seed. It:

1. Fetches the Cardano recovery transaction from Koios.
2. Rebuilds the Winternitz digest from the beneficiary credential, the lovelace amount, the validity-range start (converted from the slot), and the leaf index in the redeemer.
3. Confirms the rebuilt digest matches the value recorded in the public evidence.
4. Asks the Midnight Preview and Preprod indexers whether a known contract stores that digest or the Keccak bound.

On 18 December 2026 the rebuilt digest was `faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f` and matched the evidence. The public Midnight store contained it. The report sets `signatureCheckedOnChain: false` and `counterInSignedMessage: false` for that store, because the deployed contract is the small one.

A GitHub Actions workflow (`attest-keel-prove.yml`) compiles the full `attestKeel` circuit on a runner with more memory than the sandbox, so the signature-checked proof can be produced without the 4 GB limit.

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
