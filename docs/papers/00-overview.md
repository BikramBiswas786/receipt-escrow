# Overview: Q-VITRN, Keel, and the Migration Shield

This folder contains four short papers written from the code and the evidence, not from a claim of a finished post-quantum system.

| Paper | Subject | Live status |
|---|---|---|
| 01 | Q-VITRN hybrid asset and token standard | Preview and Preprod indexed; source fixes not yet redeployed |
| 02 | Keel dead man's treasury | Preprod firewall live; 63 tADA old locks swept 18 Dec 2026 |
| 03 | Migration shield (hash binding) | Signature-checked attest is on Preview. Contract d4f43d24…, call 00447611…, block 595687. Not a light client. |
| 04 | Hybrid-7 verifier rotation | Indexed on Preview and Preprod. Hybrid-8 mint is a separate Preview contract a23fa62f…, mint 00363011…, block 595849. |

**What is not claimed, in any paper:** an on-chain ML-DSA verifier, an end-to-end post-quantum construction, a bridge that moves assets, a light client, an accepted MIP, or a mainnet deployment.

The Compact proof is an elliptic-curve zk-SNARK. The Cardano cold path is a one-time hash signature. The hot path is Ed25519. An off-chain ML-DSA-65 key is committed by its Blake2b hash and is not checked by either chain.
