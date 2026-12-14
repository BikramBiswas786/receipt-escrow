# Hardware-backed treasury continuity for Cardano

Draft. Not submitted to Project Catalyst or Intersect. No letter of intent. No schedule.

## What already runs

Cardano preprod, live script `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4`:

- Deploy [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102)
- Heartbeat [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879), 25 tADA stayed in the vault
- Recovery [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e), 12 tADA paid to a script

That UTxO is not this branch's script. `master` is `eb7e8b0`. This proposal is `feat/grant-readiness`.

## What this branch adds

- Source firewall `6a952eb4…`: chain id, hashed deadline, 16 leaves. Confirmed on preprod, script `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201`:

- Probe deploy [`720a9138…`](https://preprod.cardanoscan.io/transaction/720a913885dffc033a22a7294695aa5505647e4dbea3a975538b9f90ed8504ea)
- Probe recover [`ec8ad524…`](https://preprod.cardanoscan.io/transaction/ec8ad5246c2f8ab9c602daeb9fef4688cf7c18eb6c8886fac1fda47569ff8c2f), 21 tADA, hashed deadline, leaf 0
- Hold [`99e339e1…`](https://preprod.cardanoscan.io/transaction/99e339e1ef05d661b86d0ca02209d55592b9ff94268cf7d6efda61d0bf82cdc5), 21 tADA firewall plus continuity `cb1fa709…` The 25 tADA vault is not migrated.
- Cold path is Winternitz, a hash-based post-quantum signature. Hot path is Ed25519.
- `off-chain/scripts/pq.mjs`: ML-DSA-65 sign and verify. Off-chain. Not an on-chain lattice check.
- `off-chain/scripts/pkcs11-adapter.mjs`: `C_Sign` through a PKCS#11 module. Tested with SoftHSM, which is a software token. Not FIPS 140-3.
- `continuity.ak`: blake2b of the ML-DSA public key and of the Q-VITRN Preview contract. Spends only with the firewall.

## Still to fund

1. A PKCS#11 session whose key is generated on a hardware module, not SoftHSM.
2. A funded sponsor pool that submits the recover when silence hits. The watchtower classifies and refuses to broadcast without an injected submit hook.
3. An on-chain ML-DSA verifier, if and when Cardano ships one. This repo does not invent that builtin.

## Not in this draft

A budget figure, a timeline, a customer interview, SOC2, MiCA, or a claim that the live vault uses the new script.
