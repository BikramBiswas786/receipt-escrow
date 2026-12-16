# Keel

Keel is a dead-man treasury on Cardano with a hash-based post-quantum recovery path. Primary signers can withdraw only while they keep checking in (Ed25519 hot path). After silence, one unused Winternitz leaf recovers or re-arms the vault. That leaf is a hash-based signature (NIST SP 800-208 family) over a 32-byte digest of the beneficiary, the lovelace, and the validity start. A separate sponsor input pays the network fee, up to 2 tADA. There is no protocol fee.

On `feat/grant-readiness` the cold path is the post-quantum recovery. ML-DSA-65 is the off-chain custody signature (`off-chain/scripts/pq.mjs`). A companion continuity lock binds the blake2b of that ML-DSA public key and of a Q-VITRN Midnight Preview contract. This is not an on-chain lattice verifier and not a claim that the whole ledger is quantum-safe. Ed25519 is the path that works while the signers are alive. The hash path opens only after silence. Cardano still requires a verification-key collateral output. That output is dust, not the vault. The validators are open. A KMS, a hosted relayer, and an attestation service are not in this repository.

The shield and the seal were the cardano-init envelopes: a Keccak-256 commitment, a bound payout, and ContractsLibrary `is_authorized` unmodified. The 1-byte WOTS vault was a cost probe. It cannot bind a transaction. Those sources are in [archive/](archive/README.md). The firewall is the product. Spec: [spec/firewall.md](spec/firewall.md). Post-quantum boundary: [spec/pq.md](spec/pq.md).

The repository slug is `receipt-escrow` because that is the name [cardano-init](https://github.com/input-output-hk/cardano-init) v0.6.1 wrote on the first commit (`--on-chain aiken --off-chain meshjs --devnet yaci`). The product is Keel. ContractsLibrary Aiken `v0.2.0`.

## Half-quantum cross-chain

The chains have not upgraded. Cardano still requires an Ed25519 collateral. Midnight's proof is still an elliptic-curve zk-SNARK. The application layer is hash-based, which is the post-quantum part that exists today.

| Layer | Today | When the host ships a lattice verify |
| --- | --- | --- |
| Cardano recovery | Winternitz over blake2b-256, 16 leaves | Same digest slot, lattice signature |
| Midnight attestation | `attestKeel` stores the recovery digest and `keccak(vaultId \|\| digest)` | Same slot, lattice or hash-based proof |
| Custody | ML-DSA-65 off-chain, `blake2b` of the public key on the continuity lock | On-chain check if CIP-0206 lands |

`midnight/keel_heartbeat.compact` has `attestKeel`. It does not walk the Winternitz chains and it does not spend the vault. The hash is the signal that crosses.

```bash
cd off-chain && node scripts/use.mjs status
cd off-chain && node scripts/use.mjs open
```

`status` reads the public preprod outputs. The 21 tADA hold is alive until 2026-12-30. The original 25 tADA vault is alive until 2026-12-27. Neither can be opened before that.

`open` locks 21 tADA that is already silent and recovers it with one blake2b Winternitz leaf. Confirmed: lock [`75819d84…`](https://preprod.cardanoscan.io/transaction/75819d8447ff02e3966e9c88db18975fc8dddc5388ce5325c4295f6413f0986d), recover [`02b499a7…`](https://preprod.cardanoscan.io/transaction/02b499a70d0cf236868052aab0477d49c4038c2f920fe10a698b7b94c64b4919). Digest `faaffac2…`. Midnight keccak bind `08a36527…`. Evidence: [evidence/usable-open.json](evidence/usable-open.json). The leaf key is not in git.

`node scripts/bridge-intent.mjs` packs that bind into Word 9 of a Mode 1 intent and writes [evidence/unified-crosschain-receipt.json](evidence/unified-crosschain-receipt.json). The intent is not submitted. `node scripts/guardian.mjs selftest` refuses a reused leaf after an fsync and a read-back. `node scripts/watch.mjs` reads the two preprod vaults and does not submit. [off-chain/inspector.html](off-chain/inspector.html) is the same read.

The EVM cold path is back in [evm/](evm/). `IColdVerifier` is on `KeelFirewall`. Foundry 1.5.1, this tree: Keccak `verifyRecover` max 140,253 gas. BLAKE2b `recover` max 3,925,142 gas. Not deployed. Not the Cardano vault. The early scaffold (`shield.ak`, `seal.ak`, `giftcard.ak`, `receipt.ak`) stays in [archive/on-chain/](archive/on-chain/).

**Team:** Bikram Biswas, solo (`BikramBiswas786`)

## Firewall v2 (grant-readiness)

Live on preprod. Script hash `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201`. Hashed deadline, chain id, 16 leaves. Continuity lock binds ML-DSA-65 public key commit and Q-VITRN hybrid-6 profile. The original 25 tADA vault (`76937032…`) is untouched.

| | |
| --- | --- |
| Firewall | `addr_test1wp4f2t45tgwza58ue2a00zcum8am7alkcp7re5ssr6e7yqg9y6x24` |
| Script hash | `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201` |
| Continuity | `addr_test1wr93lfcfcmakznaf8vjr43ms5tp44nwhzps3nrdjch97uysfwuul6` (`cb1fa709…`) |
| Probe deploy | [`720a9138…`](https://preprod.cardanoscan.io/transaction/720a913885dffc033a22a7294695aa5505647e4dbea3a975538b9f90ed8504ea) |
| Probe recover | [`ec8ad524…`](https://preprod.cardanoscan.io/transaction/ec8ad5246c2f8ab9c602daeb9fef4688cf7c18eb6c8886fac1fda47569ff8c2f) |
| Hold + bind | [`99e339e1…`](https://preprod.cardanoscan.io/transaction/99e339e1ef05d661b86d0ca02209d55592b9ff94268cf7d6efda61d0bf82cdc5) |
| ML-DSA commit | `8cead8ae…` (off-chain, `@noble/post-quantum`) |
| Q-VITRN bind | `qvitrn-hybrid-6:58cd0ce8…` (Midnight Preview) |

Evidence: [evidence/firewall-v2-preprod.json](evidence/firewall-v2-preprod.json). The 16 December rebuild is a new UTxO on that same BLAKE2b script. Probe deploy [`929cac2b…`](https://preprod.cardanoscan.io/transaction/929cac2b8b43b349fccf06ada84914100999087d5c58b9c3851b8159ef8090d4), probe recover [`0d2cfebe…`](https://preprod.cardanoscan.io/transaction/0d2cfebe6af53359ea2bc01ba37288b71344024812d436c0ce4bea366c1eb132), hold and bind [`fb01766b…`](https://preprod.cardanoscan.io/transaction/fb01766b846be849b31e2961eed63fdd2c40dc70f1c8ae9b6d98a111ffa74411). The earlier v2 UTxO [`99e339e1…`](https://preprod.cardanoscan.io/transaction/99e339e1ef05d661b86d0ca02209d55592b9ff94268cf7d6efda61d0bf82cdc5) is still there. Spec: [spec/firewall.md](spec/firewall.md), [spec/pq.md](spec/pq.md). `aiken check` on the active tree is 31 checks, 0 errors. Grant drafts: [grants/](grants/).

## Original firewall (master baseline)

Live on preprod. One unparameterized script, so the reference script on the output is the payment credential. 25 tADA was heartbeated and stayed 25 tADA. 12 tADA was recovered, after silence, onto the sponsor script. Leaf 0 of that vault is spent. The sponsor, not the vault, funded the fee.

| | |
| --- | --- |
| Firewall | `addr_test1wpmfxupj02pkjekspyu5xuwnfxtgk5waf80e8nvcdrntfaq9lmttp` |
| Script hash | `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4` |
| Deploy | [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102) |
| Heartbeat | [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879) |
| Recovery | [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e) |
| Silence extended to | 2026-12-27 21:23 UTC |
| Ceremony | `node off-chain/scripts/firewall-cli.mjs ceremony` |

The ceremony command is a software signer. It splits a fresh seed 2-of-3 in this process, rebuilds it from two shares, and prints the public root only. `node off-chain/scripts/firewall-cli.mjs pkcs11` refuses to sign unless `KEEL_PKCS11_MODULE` loads. `node off-chain/scripts/signer-daemon.mjs selftest` serves that public view on `127.0.0.1` and refuses a counter rollback. It is not a hardware module and not a certification.

`node off-chain/scripts/watchtower.mjs once off-chain/scripts/vaults.example.json` classifies the public preprod deadline. It does not submit. A webhook is used only when `KEEL_WATCHTOWER_WEBHOOK` is set. The continuity value is a hash of the report, not an auditor signature.

## Try it

Ten minutes, one browser, no seed, no transaction. [docs/TRY.md](docs/TRY.md).

```bash
git clone https://github.com/BikramBiswas786/receipt-escrow.git
cd receipt-escrow
just frontend
```

Open `http://127.0.0.1:8080/`. The page reads public preprod Koios. Set `KOIOS_URL` or `BLOCKFROST_PROJECT_ID` in [off-chain/.env.example](off-chain/.env.example) only if you want a different provider.

## Preprod

The entry is the shield deployed after the output check. Family `6b65656c` (`keel`) and version 1 are datum labels on that one script. The issuer is the authorizer, which is the project payment key. The preimage is not in the repository. 15 tADA, closed until 2026-12-27 19:27 UTC.

| | |
| --- | --- |
| Address | `addr_test1wqaevlqwhs0vudkzd0z9rwsgfj899ha7ndl6e7u44xm97fcrg92wq` |
| Applied script hash | `3b967c0ebc1ece36c26bc451ba084c8e52dfbe9b7facfb95a9b65f27` |
| Transaction | [`e4936ea0…`](https://preprod.cardanoscan.io/transaction/e4936ea0ee1a6f74f77734d9ef839cc76d03da1ccda1b2539ed8ea6572eb3360) |
| Claim hash | `d6649790221c23af4250de8b4158d455a723f3d32d84676e063277f771d85bd8` |
| Parameter | authorizer only |

The seal, same payout rule, no profile fields, is a second lock on its own script. 20 tADA, closed until 2026-12-27 19:28 UTC. Preimage is not in the repository.

The 1-byte WOTS vault is a cost probe, not the firewall. It signs one byte, so it cannot bind a recipient or an amount. `require_script` is true on that lock, and a reference script sits on the output. 20 tADA, closed until 2026-12-27 19:48 UTC. Do not treat it as the treasury.

| | |
| --- | --- |
| Address | `addr_test1wrze0wnd5emmdkk493khn5ta7e247aaxxuun5k4wc63wnfsmtpjv2` |
| Script hash | `c597ba6da677b6dad52c6d79d17df6555f77a637393a5aaec6a2e9a6` |
| Transaction | [`71103f0d…`](https://preprod.cardanoscan.io/transaction/71103f0d86ae9056d880d21971e708f7d4531d13b105ce7035653b29c2a5c023) |
| Beneficiary | the vault script itself |
| CLI | `node off-chain/scripts/keel.mjs keygen` |

| | |
| --- | --- |
| Address | `addr_test1wprtsz2tqyw63djl9ypgrv2a79j6297lzyn63cgeaf0sg6s3acrh9` |
| Applied script hash | `46b8094b011da8b65f290281b15df165a517df1127a8e119ea5f046a` |
| Transaction | [`0df998dd…`](https://preprod.cardanoscan.io/transaction/0df998dd9ca5c7e52a32e5e426b94f3f1334a9fb6f65253fe62cf341ae874581) |
| Claim hash | `2c00b1739383258f6234cab7b6ac4511223b20a14530c40337a76aa24e2705fa` |

Locks made before this spend rule do not bind the output. They are not the entry. Do not spend them by revealing a preimage in a public mempool.

| | What it was | Transaction |
| --- | --- | --- |
| Shield, four parameters | 10 tADA, output not bound | [`77f97c8b…`](https://preprod.cardanoscan.io/transaction/77f97c8b3710a85ddc522f56092dbf0ef4781290c23e8a64a3eaba731a6af6f4) |
| Seal, open demo | 5 tADA, preimage is the test string | [`51c55bdc…`](https://preprod.cardanoscan.io/transaction/51c55bdc3d40219ab0540dec0b99d75d0b801ae4f856385724eeb2f94891cbb6) |
| Seal, held | 20 tADA, output not bound | [`e9741592…`](https://preprod.cardanoscan.io/transaction/e97415921b5a5b5337b68695fa845afadc65c5d5ce0962d0657823b0c5c578ee) |

Funding: [`e1122a84…`](https://preprod.cardanoscan.io/transaction/e1122a8421cef6bd1ed839eefbf219773050821273e57cb93bafaa14728925c1), 10,000 tADA. Machine-readable copy: [evidence/preprod-keel.json](evidence/preprod-keel.json).

## Rules, and the check that covers each one

The scaffold sources now live in [archive/](archive/README.md), so they are not part of `aiken check` in `on-chain/`. The last full run before that move was 74 checks, 0 failures: twenty shield, ten seal, eight 1-byte WOTS, seven gift-card and deadline-receipt, plus the firewall. This environment did not re-run Aiken after the move. Do not quote 74 as the current active count. Spec: [spec/firewall.md](spec/firewall.md), [archive/spec/seal.md](archive/spec/seal.md), [archive/spec/shield.md](archive/spec/shield.md), [archive/spec/wots.md](archive/spec/wots.md). Self-review, not an external audit: [spec/review.md](spec/review.md).

| Rule | What it says | Check |
| --- | --- | --- |
| C1 | Key claim at or after the deadline, beneficiary signed, authorizer accepted, value paid to the beneficiary | `seal_opens_by_key_after_deadline` |
| C2 | Preimage claim at or after the deadline, hash matches, value paid to the beneficiary | `seal_opens_by_preimage` |
| R1 | Key claim before the deadline | `seal_refuses_early_key` |
| R2 | Preimage claim before the deadline | `seal_refuses_early_preimage` |
| R3 | Wrong preimage | `seal_refuses_wrong_preimage` |
| R4 | Key claim with no signature | `seal_refuses_unsigned_key_claim` |
| R5 | A different key signs | `seal_refuses_wrong_key` |
| R6 | No datum | `seal_refuses_missing_datum` |
| R7 | Empty preimage | `seal_refuses_empty_preimage` |
| R8 | Preimage pays a different address | `seal_refuses_preimage_redirect` |

| Rule | What it says | Check |
| --- | --- | --- |
| S1 | Key claim, issuer is the authorizer, value paid to the beneficiary | `shield_opens_by_key` |
| S2 | Preimage claim, hash matches, value paid to the beneficiary, no signature | `shield_opens_by_preimage` |
| S3 | A different non-empty family is only a label. It does not change the script | `shield_opens_with_other_family_label` |
| S4 | Empty family | `shield_refuses_empty_family` |
| S5 | Issuer is not the authorizer key | `shield_refuses_wrong_issuer` |
| S6 | Version 0 | `shield_refuses_version_zero` |
| S7 | Right beneficiary, wrong authorizer | `shield_refuses_other_authorizer` |
| S8 | Preimage pays someone else | `shield_refuses_preimage_to_other` |
| S9 | Preimage pays the beneficiary too little | `shield_refuses_short_pay` |
| S10 | Preimage splits the value away from the beneficiary | `shield_refuses_split_away` |
| S11 | Key path pays someone else | `shield_refuses_key_redirect` |
| S12 | Preimage pays the lovelace and keeps a native token | `shield_refuses_kept_token` |
| S13 | Preimage pays the lovelace and the token | `shield_opens_when_token_is_paid` |

Early, wrong preimage, unsigned, other key, missing datum, and empty preimage are refused on the shield as well (`shield_refuses_*`).

The generated gift card (5 checks) and the earlier deadline receipt (2 checks) were part of the 74-check tree. Their source is in [archive/](archive/README.md). They are not in the active Aiken directory.

## Price

None. The script does not charge a fee. The 0.5% figure that was in an earlier draft of this file was not enforced on-chain, and it has been removed.

## What this is not

Not an on-chain lattice signature check. Not a claim that the Cardano ledger is post-quantum. The hot path while the heartbeat is current is Ed25519. The silent recovery path is Winternitz (hash-based, post-quantum construction). ML-DSA-65 is off-chain custody only. The 1-byte WOTS vault does not bind a payout. Collateral is still a verification key. Not mainnet. Not an external audit. Not a protocol fee. Not a KMS or FIPS module. Q-VITRN is not ported here; the continuity lock only binds a commitment.

## Commands

```bash
just build          # on-chain first, so the blueprint exists
just test           # on-chain checks, then the MeshJS unit tests
just frontend       # docs/ on port 8080, public preprod Koios
```

Unapplied blueprint hashes, from `blueprint/plutus.json`:

| Validator | Hash |
| --- | --- |
| `giftcard.gift_card` | `876dbae38b2798316a0e0286c927477721d3cf0d8d035069a1964779` |
| `giftcard.redeem` | `8852c93eced77bf2f47bf8dcfae478e32556b98df0533235f8cf7655` |
| `receipt.receipt` | `80f0c421e3039808618426135ffde5a5818dc3b77e6d772b440b45db` |
| `seal.seal` | `b95fdf638c728e07a6466b045283c4b98f8246a5cd002b5311722628` |
| `shield.shield` | `94aa4d5d2fde62d81c261477a343efd8b79b8637cd9173c1396e5709` |

## Layout

```
receipt-escrow/
├── on-chain/validators/firewall.ak   # dead-man treasury (Winternitz cold path)
├── on-chain/validators/continuity.ak # ML-DSA + Q-VITRN bind
├── off-chain/scripts/pq.mjs          # ML-DSA-65 custody
├── off-chain/scripts/pkcs11-adapter.mjs
├── spec/pq.md                        # post-quantum boundary
├── docs/q-vitrn-keel-connection.md    # cross-project analysis
├── grants/                           # Catalyst and Midnight drafts
├── evidence/                         # preprod tx hashes
└── pitch.md
```
