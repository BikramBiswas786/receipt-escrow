# Keel

Keel is a Cardano lock whose claim identity is a Keccak-256 commitment. A payroll, a grant, or a treasury can sit until a date. After that date the beneficiary takes it with today's Cardano key, or the holder of the preimage takes it without that key. A later signature scheme does not force the value to be re-issued, because the lock never named the old key as its identity.

The repository slug is `receipt-escrow` because that is the name [cardano-init](https://github.com/input-output-hk/cardano-init) v0.6.1 wrote on the first commit (`--on-chain aiken --off-chain meshjs --devnet yaci`). The product is Keel. ContractsLibrary Aiken `v0.2.0` supplies `is_authorized`, unmodified.

**Team:** Bikram Biswas, solo (`BikramBiswas786`)

## Try it

Ten minutes, one browser, no seed, no transaction. [docs/TRY.md](docs/TRY.md).

```bash
git clone https://github.com/BikramBiswas786/receipt-escrow.git
cd receipt-escrow
just frontend
```

Open `http://127.0.0.1:8080/`. The page reads public preprod Koios. Set `KOIOS_URL` or `BLOCKFROST_PROJECT_ID` in [off-chain/.env.example](off-chain/.env.example) only if you want a different provider.

## Preprod

Same applied script. Authorizer is the project payment key. Two outputs.

| | Open demonstration | Held lock |
| --- | --- | --- |
| Purpose | The preimage is the test string, so anyone can see the claim hash match | Preimage is not in this repository |
| Locked | 5 tADA | 20 tADA |
| Opens | already open (`unlock_after = 0`) | 2026-12-27 17:14 UTC |
| Claim hash | `df6bb581ae48ea3b3624f8958e3c2e1766af40597af33fd4a92c702cf2bcd2ff` | `f18cb576db6171abbdf669795798666d8970c21cc37c29f280954d647f21efd5` |
| Transaction | [`51c55bdc…`](https://preprod.cardanoscan.io/transaction/51c55bdc3d40219ab0540dec0b99d75d0b801ae4f856385724eeb2f94891cbb6) | [`e9741592…`](https://preprod.cardanoscan.io/transaction/e97415921b5a5b5337b68695fa845afadc65c5d5ce0962d0657823b0c5c578ee) |

| | |
| --- | --- |
| Script address | `addr_test1wpjqjd33qxsrkr5ect80jh94j09trntpq80ll4wzlaf8e6sujnzvw` |
| Applied script hash | `6409363101a03b0e99c2cef95cb593cab1cd6101dfffd5c2ff527cea` |
| Reference script | in the 5 tADA transaction |
| Funding | [`e1122a84…`](https://preprod.cardanoscan.io/transaction/e1122a8421cef6bd1ed839eefbf219773050821273e57cb93bafaa14728925c1), 10,000 tADA |

Machine-readable copy: [evidence/preprod-keel.json](evidence/preprod-keel.json).

## Rules, and the check that covers each one

`just test-on-chain` runs 16 checks, 0 failures. Spec: [spec/seal.md](spec/seal.md). Self-review, not an external audit: [spec/review.md](spec/review.md).

| Rule | What it says | Check |
| --- | --- | --- |
| C1 | Key claim at or after the deadline, beneficiary signed, authorizer accepted | `seal_opens_by_key_after_deadline` |
| C2 | Preimage claim at or after the deadline, hash matches, no signature | `seal_opens_by_preimage` |
| R1 | Key claim before the deadline | `seal_refuses_early_key` |
| R2 | Preimage claim before the deadline | `seal_refuses_early_preimage` |
| R3 | Wrong preimage | `seal_refuses_wrong_preimage` |
| R4 | Key claim with no signature | `seal_refuses_unsigned_key_claim` |
| R5 | A different key signs | `seal_refuses_wrong_key` |
| R6 | No datum | `seal_refuses_missing_datum` |
| R7 | Empty preimage | `seal_refuses_empty_preimage` |

The generated gift card (5 checks) and the earlier deadline receipt (2 checks) still pass. They are the scaffold. Keel is the entry.

## The desk

0.5% of locked value, 2 ADA floor, paid by the locker. A 50,000 ADA payroll is 250 ADA. An enterprise that wants the parameter, the datum, and an evidence pack for its own reviewer pays a setup fee on top. The script does not change. Pitch: [pitch.md](pitch.md).

## What this is not

Not a lattice signature check. Not a claim that Cardano is post-quantum. Cardano still spends with Ed25519, and the Aiken proof is an elliptic-curve zk proof. Keel does not verify ML-DSA. The commitment is the part that survives a later key scheme. Not mainnet. Not an external audit.

## Commands

```bash
just build          # on-chain first, so the blueprint exists
just test           # 16 on-chain checks, then the MeshJS unit tests
just frontend       # docs/ on port 8080, public preprod Koios
```

Unapplied blueprint hashes, from `blueprint/plutus.json`:

| Validator | Hash |
| --- | --- |
| `giftcard.gift_card` | `876dbae38b2798316a0e0286c927477721d3cf0d8d035069a1964779` |
| `giftcard.redeem` | `8852c93eced77bf2f47bf8dcfae478e32556b98df0533235f8cf7655` |
| `receipt.receipt` | `80f0c421e3039808618426135ffde5a5818dc3b77e6d772b440b45db` |
| `seal.seal` | `f3156bc7e5182eccd39a9bd82c6ea9122ccbf9c8dc62d572602e3998` |

## Layout

```
receipt-escrow/
├── on-chain/validators/seal.ak    # Keel
├── on-chain/validators/receipt.ak # scaffold deadline lock
├── on-chain/validators/giftcard.ak
├── off-chain/                     # MeshJS
├── spec/seal.md                   # the rules
├── spec/review.md                 # self-review
├── evidence/preprod-keel.json
├── docs/                          # the preprod page, `just frontend`
└── pitch.md
```
