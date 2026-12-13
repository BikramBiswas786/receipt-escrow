# receipt-escrow

A Cardano migration seal. The claim identity is a Keccak-256 commitment, so a later signature scheme does not force a re-issue. Started with [cardano-init](https://github.com/input-output-hk/cardano-init) v0.6.1 (`--on-chain aiken --off-chain meshjs --devnet yaci`) and [ContractsLibrary](https://github.com/input-output-hk/contracts-library) Aiken `v0.2.0`.

**Team:** Bikram Biswas (`BikramBiswas786`)

## What it does

- **Gift card.** The generated one-shot mint. One token, one seed UTxO, burn to redeem.
- **Receipt.** A deadline lock. Beneficiary and unlock time. ContractsLibrary `is_authorized` on the spend.
- **Seal.** The product. Datum is a Keccak-256 claim hash, a beneficiary, and an unlock time. After the time, `ByKey` needs the beneficiary and the authorizer. `ByPreimage` needs the preimage and nothing else. Spec: [spec/seal.md](spec/seal.md). Pitch: [pitch.md](pitch.md).

`just test-on-chain` runs 12 checks. `just test-off-chain` runs the MeshJS unit tests. `just frontend` serves the preprod page on port 8080. It reads public Koios. No key.

## Preprod

Applied seal (authorizer = project payment key). Reference script and inline datum are in the lock transaction.

| | |
| --- | --- |
| Script hash | `6409363101a03b0e99c2cef95cb593cab1cd6101dfffd5c2ff527cea` |
| Script address | `addr_test1wpjqjd33qxsrkr5ect80jh94j09trntpq80ll4wzlaf8e6sujnzvw` |
| Lock tx | [`51c55bdc3d40219ab0540dec0b99d75d0b801ae4f856385724eeb2f94891cbb6`](https://preprod.cardanoscan.io/transaction/51c55bdc3d40219ab0540dec0b99d75d0b801ae4f856385724eeb2f94891cbb6) |
| Locked | 5 tADA |
| Claim hash | `df6bb581ae48ea3b3624f8958e3c2e1766af40597af33fd4a92c702cf2bcd2ff` |
| Funding tx | [`e1122a8421cef6bd1ed839eefbf219773050821273e57cb93bafaa14728925c1`](https://preprod.cardanoscan.io/transaction/e1122a8421cef6bd1ed839eefbf219773050821273e57cb93bafaa14728925c1) |

Page: `docs/index.html`. `just frontend`, then open `http://127.0.0.1:8080/`.

Unapplied blueprint hashes:

| Validator | Hash |
| --- | --- |
| `giftcard.gift_card` | `876dbae38b2798316a0e0286c927477721d3cf0d8d035069a1964779` |
| `giftcard.redeem` | `8852c93eced77bf2f47bf8dcfae478e32556b98df0533235f8cf7655` |
| `receipt.receipt` | `80f0c421e3039808618426135ffde5a5818dc3b77e6d772b440b45db` |
| `seal.seal` | `f3156bc7e5182eccd39a9bd82c6ea9122ccbf9c8dc62d572602e3998` |

A desk charges 0.5% to lock a payment until a date, 2 ADA floor. The hash is the identity. The current key is a convenience. That is the business.

## Architecture

```
receipt-escrow/
├── Justfile                    # Task orchestration
├── AGENTS.md                   # Guidance for AI coding agents (CLAUDE.md imports it)
├── on-chain/                   # Aiken
├── off-chain/                  # MeshJS (TypeScript)
├── devnet/                     # Yaci DevKit (TypeScript)
├── blueprint/                  # CIP-57 Plutus blueprint (drop or build plutus.json here)
├── spec/                       # Protocol specification (plain Markdown)
└── README.md
```

## Quick Start

```bash
just build    # Build all components (on-chain first, so the blueprint exists)
just test     # Build the blueprint, then run every component's tests in order
just clean    # Remove build artifacts
```

## Development

`build`, `test`, and `clean` run from the top level. Some components also expose a long-running `dev` — a watch mode, a local devnet, or a REPL. Not every component has one (it's optional), so check with `just -f <dir>/Justfile --list` and run it directly, e.g. `just -f <dir>/Justfile dev`.

When a component provisions a local devnet, its `dev` writes the connection details into `.env` and the off-chain component connects to it automatically; with no local devnet it falls back to Demeter's Blockfrost-compatible API (needs `DEMETER_API_KEY`). You never wire this by hand — it follows the presence of `INDEXER_URL` in `.env`.

## On-chain: Aiken

The `on-chain/` directory contains the smart contract logic written in Aiken.

```bash
just build-on-chain
just test-on-chain
```

## Off-chain: MeshJS

The `off-chain/` directory contains the transaction building and submission logic written in TypeScript.

```bash
just build-off-chain
just test-off-chain
```

## Devnet: Yaci DevKit

The `devnet/` directory runs a local throwaway chain via Yaci DevKit. `just test-integration` spins it up, runs an integration smoke test, and tears it down; `just -f devnet/Justfile dev` starts a persistent devnet that off-chain components connect to automatically (via `.env`).

```bash
just test-integration
```

## Network

The active network is controlled by a single variable — `CARDANO_NETWORK` in [`.env`](.env) — which every component reads at runtime. This project is generated for **preview**:

```bash
CARDANO_NETWORK=preview
```
To target a different network, edit that one line to `preview`, `preprod`, or `mainnet` and re-run your component's `just` task. Public networks also require a [Demeter](https://demeter.run) API key for that network (`DEMETER_API_KEY`) — set it alongside `CARDANO_NETWORK` in `.env`.
