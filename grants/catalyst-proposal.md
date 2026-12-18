# Half-quantum treasury continuity

Prototype for funding. Not submitted. No letter of intent.

## What is live

Cardano preprod. Dead-man treasury. Signers withdraw while they check in. After silence, one unused Winternitz leaf recovers the funds. The leaf is a hash-based signature over blake2b-256.

| | |
| --- | --- |
| Script | `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201` |
| Probe recover | [`0d2cfebe…`](https://preprod.cardanoscan.io/transaction/0d2cfebe6af53359ea2bc01ba37288b71344024812d436c0ce4bea366c1eb132) |
| Continuity | `cb1fa709…`, binds `blake2b` of an ML-DSA-65 public key and of a Q-VITRN profile |
| Earlier vault | `76937032…`, 25 tADA heartbeated, 12 tADA recovered to a script |
| Receipt | `receipt-v1`, recover `02b499a7…`, Word 9 `08a36527…`, not submitted to Midnight |

## Half quantum

The chains have not upgraded. Cardano collateral is still Ed25519. Midnight's proof is still an elliptic-curve zk-SNARK. The application layer is hash-based.

- Cardano recovery: Winternitz over blake2b-256. This is the post-quantum part that runs today.
- Midnight attestation: `attestKeel` in `midnight/keel_heartbeat.compact` stores the recovery digest and `keccak(vaultId || digest)`. It does not walk the Winternitz chains.
- Custody: ML-DSA-65 off-chain. The continuity lock stores `blake2b` of the public key.

When Cardano ships a lattice verify and Midnight ships a lattice or hash-based proof, the same digest slot accepts that signature. That is the path from half quantum to post-quantum. This repository does not invent those host primitives.

## What funding builds

1. Deploy `attestKeel` on Midnight Preprod and index one attestation against a live Keel recovery digest.
2. A sponsor pool that submits the Cardano recover when silence hits. The watchtower classifies and refuses to broadcast without an injected submit hook.
3. A PKCS#11 session whose key is generated on a hardware module. `KEEL_HSM_CLASS=hardware` already refuses a SoftHSM token. The hardware module is not plugged in. Not a certification.
4. An external review of the hash-based recovery and the cross-chain hash bind. Not a certification.

## Not in this proposal

An on-chain ML-DSA verifier, a quantum-safe ledger, mainnet, a budget figure, a timeline, or a claim that the Midnight proof is post-quantum.
