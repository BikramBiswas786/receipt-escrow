# What was built, and what still pays if the math becomes free

**Status:** Preview and Preprod. Not mainnet. Not a bridge. Not end-to-end post-quantum.  
**Date:** 18 December 2026.

## Abstract

Q-VITRN is a hybrid asset and token standard on Midnight. Keel is a one-time hash treasury with a heartbeat. The migration shield binds a Cardano recovery digest to a Midnight contract by a shared hash and, on one Preview contract, an Ed25519 signature over that hash and a counter. None of these is a lattice verifier. The Compact proof is an elliptic-curve zk-SNARK. If a later chain upgrade makes lattice verification native and free, the primitive stops being a product. The revenue that remains is the operation: migration, custody, conformance, and the continuity ceremony.

## 1. What was built

**Q-VITRN.** Ten Compact profiles. A register path that pins the minter's Ed25519 key. A network word set in the constructor and checked on issue, grant, and lock. Hybrid-7 replaces and rolls back verifier keys on a live 2-of-3 contract. Hybrid-8 mints a note only for the constructor key, on Preview contract `a23fa62f…`, mint `00363011…`, block 595849.

**Keel.** A Winternitz one-time leaf with an on-chain used-mask. A software signer labeled `software`. A PKCS#11 adapter that refuses to sign when no module is set. A leaf counter that advances only on a successful note.

**The shield.** Cardano Preprod holds the recovery. Midnight Preview stores the digest. Contract `d4f43d24…` checks an Ed25519 signature over the vault, the digest, the Cardano transaction id, and the next attestation count. Call `00447611…`, block 595687. Midnight does not verify the Cardano transaction. The link is a hash both sides can recompute, plus that signature.

## 2. The three items that could change

**The Preprod network word.** The source sets the network name in the constructor and checks it. A deploy gate now refuses a constructor word that does not match the named target, so a Preprod deploy cannot be given the Preview word. The copies already on Preprod cannot be edited. They still carry the old word. The official Preprod RPC and indexer were retired; a new deploy needs a Blockfrost Preprod token and a funded wallet, and the faucet requires a captcha. That deploy has not been made.

**The 2-of-3 committee.** Distinct keys were already required. A production assemble now also requires three ceremony ids. One script run is refused. Three calls to `generateMember`, each with its own id, assemble. The historical hybrid-7 keys were one run and one operator. The new gate does not rewrite that history and does not create three people.

**The signer.** `KEEL_SIGNER_MODE=production` refuses the software signer. The PKCS#11 path still refuses when no module is configured. SoftHSM could not be installed in this environment, so the hardware path has not been exercised here. This is not an HSM and not a FIPS 140-3 certification.

## 3. The `.env`

The tracked `.env` is removed from the index from this commit on. The only value it ever held was `CARDANO_NETWORK=preview`. The URLs were empty. No key was in it, so nothing needs rotating. Old commits still contain that network name. It is not a secret.

## 4. Revenue if the chain makes this free

A native lattice verify removes the reason to pay for the signature. It does not remove the reason to pay for the rest.

- **Migration.** The shield moves a digest and a proof of who signed it. A free verify does not move an existing Cardano receipt or a Midnight balance. The work is the ceremony, the dual-check, and the record.
- **Conformance.** The profile matrix is a contract other issuers can be tested against. The suite and the evidence are the product, the way a free protocol still has a paid conformance lab.
- **Custody.** The software signer is labeled and refused in production mode. An institution pays for the HSM integration, the key ceremony, and the Shamir split, not for Ed25519.
- **Continuity.** Keel is a one-time treasury with a heartbeat and a used-mask. A free lattice signature does not hold the leaves or refuse a reused index.
- **Evidence.** The indexer re-read, the rebuilt digest, and the block numbers are what an auditor takes. The chain does not write that report.

What does not survive is a price on the math. The project should not sell "post-quantum" as a feature the chain will later give away. It should sell the operation around a standard the chain can absorb.

## 5. What is still not claimed

The Compact proof is an elliptic-curve zk-SNARK. There is no on-chain lattice verify. The historical hybrid-7 committee is one operator. There is no HSM. The old Preprod copies are unchanged. This is not mainnet and not a bridge.
