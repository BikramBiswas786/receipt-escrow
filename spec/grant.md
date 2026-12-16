# Grant draft

This file was not submitted to Project Catalyst, Intersect, or the Midnight Foundation. There is no schedule in it, no letter of intent, and no compliance claim. It is the proposal that matches the repository.

## Problem

A treasury whose signers stop checking in needs a path that does not depend on the missing Ed25519 key, and a fee payer that is not the vault. Keel is that path on Cardano preprod. The cold key is a one-time hash leaf. The sponsor input pays the network fee, capped at 2 tADA. There is no protocol fee.

## Already proven

Live on Cardano preprod, script `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4`:

| | |
| --- | --- |
| Deploy | [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102) |
| Heartbeat | [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879). 25 tADA stayed in the vault. Silence runs to 2026-12-27 21:23 UTC. |
| Recovery | [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e). 12 tADA paid to the sponsor script. |

That UTxO was not migrated.

Script `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201` is deployed on preprod. It binds a chain id, stores `blake2b(deadline || salt)`, and checks the Winternitz cold path. The 16 December rebuild is probe deploy `929cac2b…`, recover `0d2cfebe…`, hold `fb01766b…`. The earlier hold `99e339e1…` is still unspent. The scaffold validators were moved to `archive/` and are no longer in that Aiken path. Active `aiken check` is 31 checks, 0 errors. `forge test` is 19 tests. One BLAKE2b chain-1 `recover` costs 3,931,982 gas. `KeccakWotsVerifier.verifyRecover` measured 141,288 gas. The routed keccak `recover` measured 234,622 gas. A chain-0 signature does not verify on the BLAKE2b router. A BLAKE2b signature does not verify on the keccak verifier. Midnight compiles and does not spend this vault. Neither EVM contract is deployed. The cold path is hash-based. The hot path is still Ed25519. There is no on-chain ML-DSA verifier.

## Architecture

Temporal rules stay in `on-chain/validators/firewall.ak` and `on-chain/validators/sponsor.ak`: heartbeat window, silence, script-only payout, sponsor fee cap. The cold-path signature check is `on-chain/lib/cold.ak` on Cardano and `KeelFirewall.coldVerifier` on the EVM. Both are Winternitz today. Replacing `cold.ak`, or pointing `coldVerifier` at another contract, is the seam. This repository does not contain ML-DSA, SLH-DSA, CIP-0206, or EIP-8141.

### Signer

`off-chain/scripts/signer-daemon.mjs` listens on `127.0.0.1`. `GET /public` returns the root, the tip, and the counter. The state file stores the counter and the used leaves, mode `0600`, and refuses a write that does not advance the counter by 1. `POST /pkcs11` calls `openPkcs11()`, which throws if `KEEL_PKCS11_MODULE` is unset, missing, or unloadable, and does not sign in software under that name.

What this is not: an HSM, a CloudHSM, a YubiHSM, FIPS 140-3, or a NIST SP 800-208 certification. The software path holds the seed in the process. A binding that calls `C_Sign` on a real module is the funded work, not this file.

### Watchtower

`off-chain/scripts/watchtower.mjs` classifies a deadline as alive, due, or silent. `holdPayload` keeps a chain-separated descriptor and sets `submitted: false`. `relay` throws unless `KEEL_RELAYER_SUBMIT=1` and the caller passes a submit function. Even then this process does not build a Cardano transaction. `notify` posts the report only when `KEEL_WATCHTOWER_WEBHOOK` is set. `continuity` is blake2b-256 of the report. It is not an auditor signature, and it is not a SOC2 or MiCA artifact.

`vaults.example.json` is the public preprod vault. Its deadline is in the live datum.

## What funding would still build

1. A PKCS#11 session that calls `C_Sign`, with the seed generated on the module. The current boundary refuses instead of pretending.
2. A funded sponsor pool and a submit hook that builds the Cardano transaction `sponsor.ak` already allows. The current relay refuses instead of pretending.
3. Nothing in this list is a certification, a customer interview, or a signed letter of intent.

## Evidence

- [evidence/firewall-preprod.json](../evidence/firewall-preprod.json)
- [spec/firewall.md](firewall.md)
- [spec/cross-chain.md](cross-chain.md)
