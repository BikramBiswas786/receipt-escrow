# Post-quantum boundary

This is the precise claim. It is not "Keel is a quantum-safe ledger."

## What is post-quantum here

The cold path is Winternitz over blake2b-256, w = 16, 67 chains, 16 leaves. That is a hash-based signature. Hash-based signatures are a post-quantum construction. NIST SP 800-208 standardizes this family. This repository is not a certification of that standard.

`off-chain/scripts/pq.mjs` signs and verifies ML-DSA-65 (FIPS 204) with `@noble/post-quantum`. The public key is 1952 bytes. The signature is 3309 bytes. Cardano does not check this signature. The continuity script stores `blake2b` of the public key.

## What is not

- The hot path is Ed25519. It is the path that works while the signers are alive. That is intentional.
- There is no on-chain ML-DSA or SLH-DSA verifier. CIP-0206 and EIP-8141 are not implemented.
- The ledger is not quantum-safe. A quantum computer does not have to break the cold path to matter if the hot path is still open.
- Q-VITRN is not ported to Cardano. Its Preview contracts are Compact. A spend there is a Keccak-256 preimage plus an Ed25519 signature. The Compact proof is an elliptic-curve zk-SNARK, so that spend is not post-quantum end to end. Q-VITRN's own status says Preprod is not ready.
- SoftHSM is a software token. `pkcs11-adapter.mjs` calls `C_Sign` through it. That is not a YubiHSM and not FIPS 140-3.

## The connection

`continuity.ak` locks a commitment to the ML-DSA-65 public key and to `qvitrn-hybrid-6` (`58cd0ce8…`, Midnight Preview). It moves only in a transaction that also spends the named firewall script. That is a binding, not a bridge.
