# Continuity between a Cardano treasury and a Midnight hybrid token

Draft. Not submitted to the Midnight Foundation. No letter of intent. No schedule.

## The two projects

Keel is a Cardano preprod dead-man treasury. Q-VITRN is a Midnight Preview hybrid token. They are not the same ledger and this draft does not pretend they are.

Q-VITRN, public review repo [qvitrn-mode1](https://github.com/BikramBiswas786/qvitrn-mode1):

- A spend is a Keccak-256 preimage plus an Ed25519 signature in one Compact circuit.
- hybrid-6 is deployed at `58cd0ce8382a5deec409cd81c26ca4162ac7567d0b2fb4dc87ae9e0011c342df`.
- The Compact proof is an elliptic-curve zk-SNARK. That spend is not post-quantum end to end.
- Q-VITRN status says Preprod is not ready. This draft does not deploy Compact onto Cardano.

## The binding

`continuity.ak` on Cardano stores `blake2b` of `qvitrn-hybrid-6:<address>` and `blake2b` of an ML-DSA-65 public key. It moves only when the Keel firewall script is spent in the same transaction. That lets a Cardano treasury point at the Midnight hybrid standard without moving Midnight state.

Keel's cold path is Winternitz. ML-DSA-65 is the off-chain custody signature. Neither replaces Q-VITRN's Ed25519 gate.

## Still to fund

A Midnight-side check that the Cardano continuity commitment matches a Preview contract, and a Preprod deployment of Q-VITRN if that network is actually available. Neither is in this repository today.
