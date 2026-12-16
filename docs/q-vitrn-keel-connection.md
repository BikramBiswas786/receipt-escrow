# Q-VITRN ↔ Keel

Keel is a Cardano preprod dead-man treasury. Q-VITRN is the Midnight asset standard. The link is hash-based.

## What crosses

Cardano continuity stores `blake2b-256` of the Q-VITRN profile bytes. Midnight `attestKeel` stores the Keel recovery digest and `keccak-256` of that digest bound to the vault id. Same public bytes, each chain's native hash.

The chains have not upgraded. Cardano collateral is Ed25519. The Midnight proof is an elliptic-curve zk-SNARK. The application layer is hash-based. That is half quantum. When the hosts ship a lattice verify, the same slots accept it.

## What is live

- Firewall `6a952eb4…` on preprod. Probe recover [`0d2cfebe…`](https://preprod.cardanoscan.io/transaction/0d2cfebe6af53359ea2bc01ba37288b71344024812d436c0ce4bea366c1eb132).
- Continuity `cb1fa709…` binds `blake2b` of an ML-DSA-65 public key and of a Q-VITRN profile.
- Q-VITRN Preprod suite run 49734027026 is indexed. See [qvitrn-mode1](https://github.com/BikramBiswas786/qvitrn-mode1).

A Keel signature does not open a Q-VITRN account. A Q-VITRN receipt does not spend the vault. Not a bridge. Not mainnet.
