# Grant note

This file was not submitted to Project Catalyst, Intersect, or the Midnight Foundation. It records what the repository already does, and what a later grant would still have to build. There is no timeline and no letter of intent.

## Already built

Cardano preprod, script `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4`:

- Deploy [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102)
- Heartbeat [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879), 25 tADA stayed in the vault
- Recovery [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e), 12 tADA paid to the sponsor script

That UTxO was not migrated. It still uses the older script.

Source, not deployed, hashes to `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201`. It binds chain id 0 into the digest, stores `blake2b(deadline || salt)` instead of the raw deadline, and checks a 16-leaf tree. `just test-on-chain` is 74 checks, 0 failures.

`forge test` runs 15 tests. A chain-1 recover costs 3,931,982 gas. A chain-0 signature does not verify. The contract is not deployed. `midnight/keel_heartbeat.compact` compiles and does not verify this signature.

## Still to fund

1. A PKCS#11 binding that actually calls `C_Sign`. `off-chain/scripts/signer.mjs` labels the working ceremony `software` and `openPkcs11()` throws if `KEEL_PKCS11_MODULE` is unset or the module does not load. It does not claim the seed stays out of RAM. It is not FIPS 140-3 and it is not a NIST SP 800-208 certification.
2. A watchtower that can notify and, separately, a funded sponsor that can broadcast. `off-chain/scripts/watchtower.mjs` classifies a deadline as alive, due, or silent, and hashes that report. The hash is not an auditor signature. Nothing in that script submits a transaction. A webhook is used only when `KEEL_WATCHTOWER_WEBHOOK` is set.
3. Keeping the cold path behind `on-chain/lib/cold.ak` and `KeelFirewall.coldVerifier`. Both are Winternitz today. This repository does not contain ML-DSA, SLH-DSA, CIP-0206, or EIP-8141.

## Not in this note

A schedule, a customer interview, a signed letter of intent, SOC2, MiCA, or a claim that the live vault uses the new script.
