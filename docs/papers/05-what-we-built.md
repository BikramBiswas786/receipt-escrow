# What was built, and what still pays if the math becomes free

**Status:** Preview and Preprod. Not mainnet. Not a bridge. Not end-to-end post-quantum.  
**Date:** 19 December 2026.

## Abstract

Q-VITRN is a hybrid asset and token standard on Midnight. Keel is a one-time hash treasury with a heartbeat. The migration shield binds a Cardano recovery digest to a Midnight contract by a shared hash and, on one Preview contract, an Ed25519 signature over that hash and a counter. None of these is a lattice verifier. The Compact proof is an elliptic-curve zk-SNARK. If a later chain upgrade makes lattice verification native and free, the primitive stops being a product. The revenue that remains is the operation: migration, custody, conformance, and the continuity ceremony.

## 1. What was built

**Q-VITRN.** Ten Compact profiles. A register path that pins the minter's Ed25519 key. A network word set in the constructor and checked on issue, grant, and lock. Hybrid-7 replaces and rolls back verifier keys on a live 2-of-3 contract. Hybrid-8 mints a note only for the constructor key, on Preview contract `a23fa62f…`, mint `00363011…`, block 595849.

**Keel.** A Winternitz one-time leaf with an on-chain used-mask. A software signer labeled `software`. A PKCS#11 adapter that refuses to sign when no module is set. A leaf counter that advances only on a successful note.

**The shield.** Cardano Preprod holds the recovery. Midnight Preview stores the digest. Contract `d4f43d24…` checks an Ed25519 signature over the vault, the digest, the Cardano transaction id, and the next attestation count. Call `00447611…`, block 595687. Midnight does not verify the Cardano transaction. The link is a hash both sides can recompute, plus that signature.

## 2. The three items that could change

**The Preprod network word.** The circuit checks the short word `preprod`, not `midnight-preprod`. Two new token-1 contracts on Preprod were deployed with that word and the indexer reads `networkName` back as `preprod`. The operable copy is `fb49dad0…`, deploy `00fa5d73…`, block 3896341. Its six verifier keys match the local compile of the source that asserts `chain == networkName`. The local token-1 vectors pass 9/9, including a refusal of `pad("preview")`. Register was proved on a GitHub-hosted runner (run 50376272749) and submitted. Register tx `00bc56ae…`, block 3896598. Issue was proved on runner 50393886122 and submitted. Issue tx `00ad31d2…`, block 3897533. The local circuit vectors refuse `pad("preview")`. The on-chain contract state contains the minter keyHash. The copies already on Preprod were not edited. Public record: `evidence/preprod-network-word.json` in qvitrn-mode1.

**The 2-of-3 committee.** Three separate processes each called `generateMember` with its own ceremony id, and `assembleCommittee` accepted them. One script run was refused in the same check. The public record is `evidence/committee-three-ceremonies.json` in qvitrn-mode1. Signing keys stayed outside git. This is three ceremonies and one operator. It does not rewrite the historical hybrid-7 keys and it does not create three people.

**The signer.** Production mode calls `C_Sign` through `pkcs11-tool` and refuses the software signer when `KEEL_PKCS11_MODULE` is unset. SoftHSM 2.6.1 advertises `EDDSA`. An `EC_EDWARDS` key labeled `keel-ed25519` was generated inside the token (`EC:edwards25519`; this OpenSC build rejects the name `EC:ed25519`). `C_Sign` with mechanism `EDDSA` returned a 64-byte signature. OpenSSL 3, outside the module, verified it as Ed25519. The private key object is sensitive, always sensitive, and never extractable, and a read of the private object wrote no key bytes. The earlier P-256 ECDSA check still stands in `evidence/pkcs11-softhsm.json`. The Ed25519 check is `evidence/pkcs11-ed25519.json`. SoftHSM is a software token. This is not a YubiHSM, not CloudHSM, and not a FIPS 140-3 certification.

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

The Compact proof is an elliptic-curve zk-SNARK. There is no on-chain lattice verify. The historical hybrid-7 committee is one operator. SoftHSM is a software token, not an HSM and not FIPS 140-3. The new Preprod contracts store `preprod`; the old copies were not edited. Register on the operable copy is indexed (block 3896598). Issue on the operable copy is indexed (block 3897533). This is not mainnet and not a bridge.
