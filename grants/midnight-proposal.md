# Hash-based continuity between a Cardano treasury and Midnight

Prototype for funding. Not submitted. No letter of intent.

## The two sides

Keel is a Cardano preprod dead-man treasury. Recovery after silence is a Winternitz leaf over blake2b-256. Q-VITRN is the Midnight asset standard. A Q-VITRN spend is a Keccak-256 preimage plus an Ed25519 intent. The Compact proof is an elliptic-curve zk-SNARK.

They are not the same ledger. The link is a hash. The packed receipt is `evidence/unified-crosschain-receipt.json`. Word 9 is `08a36527…`. No Midnight transaction was sent, so the Preview evidence count stays 111.

## The signal

`attestKeel` in `midnight/keel_heartbeat.compact` takes the public Keel recovery digest and stores:

- the digest itself
- `persistentHash([vaultId, digest])`, which is keccak-256 of those 32-byte fields

Cardano already stores `blake2b` of the Q-VITRN profile on the continuity lock. Midnight stores keccak of the Keel digest. Same public bytes, each chain's native hash. Neither side spends the other side's funds.

## Half quantum, then post-quantum

Today the authorization that crosses is hash-based. The chain proofs are not. When Midnight ships a lattice or hash-based proof, and Cardano ships a lattice verify, the same slots accept those signatures. The prototype is the slot and the indexed hash, not a claim that the ledgers are quantum-safe.

## What funding builds

A Midnight Preprod deployment of `attestKeel`, one indexed attestation against a live Keel recovery digest, and a public checker that recomputes both hashes from the same bytes.

## Not in this proposal

A bridge, a shared spent-mask, an on-chain lattice check, or a port of Compact onto Cardano.
