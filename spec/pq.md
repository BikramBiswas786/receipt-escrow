# Post-quantum boundary

Half quantum today. Post-quantum when the hosts ship the primitive.

## What is hash-based now

The cold path is Winternitz over blake2b-256, w = 16, 67 chains, 16 leaves. That is a hash-based signature. Recovery after silence uses this path. The leaf signs a domain-separated 32-byte digest.

`off-chain/scripts/pq.mjs` signs ML-DSA-65 off-chain. The continuity script stores `blake2b` of the public key. Cardano does not check the lattice signature.

`midnight/keel_heartbeat.compact` `attestKeel` stores the recovery digest and a keccak bind to the vault id. It does not walk the Winternitz chains.

## What the chains still are

- The hot path is Ed25519. A quantum adversary who breaks it still cannot open a silent vault without the unused leaf.
- Cardano collateral is a verification-key output.
- The Midnight proof is an elliptic-curve zk-SNARK. Compact 0.37.0 has no lattice verify.
- There is no on-chain ML-DSA or SLH-DSA verifier.

## The path forward

The digest slot is the seam. When Cardano ships CIP-0206 and Midnight ships a lattice or hash-based proof, that slot accepts the new signature. The chains have not upgraded. This repository does not pretend they have.
