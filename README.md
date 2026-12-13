# receipt-escrow

A new Cardano protocol, started with [cardano-init](https://github.com/input-output-hk/cardano-init) v0.6.1 (`--on-chain aiken --off-chain meshjs --devnet yaci`) and [ContractsLibrary](https://github.com/input-output-hk/contracts-library) Aiken `v0.2.0`.

**Team:** Bikram Biswas (`BikramBiswas786`)

## What it does

Two ways to lock value:

- **Gift card.** The generated one-shot mint. One token is minted against a seed UTxO. Redeeming burns that token and releases the locked assets.
- **Receipt.** A deadline lock. The datum is a beneficiary and an unlock time. The spend is allowed only when the transaction validity starts at or after that time, the beneficiary signs, and ContractsLibrary `is_authorized` accepts the authorizer credential (a key, or another script via withdraw-0).

`just test-on-chain` runs 7 checks. `just test-off-chain` runs the MeshJS unit tests.

## Preprod

The receipt script is parameterised by a verification-key credential. Applied to the project wallet's payment key, the preprod script is:

| | |
| --- | --- |
| Script hash | `c3f3aaa86ddb6284f775d562b578b41ed68a8448415027698744bed1` |
| Script address | `addr_test1wrpl824gdhdk9p8hwh2k9dtcks0ddz5yfpq4qfmfsazta5gcwag8g` |
| Faucet address | `addr_test1qrce8jsfyd5da2qayy0rsa5mhe8cufnv3nstsk6rx5mxhzr482t04hvauk79zc3le9yc40uauw5t02zleuupledvfwyss3qrpz` |

The public faucet at `faucet.preprod.world.dev.cardano.org` refused this machine (it wants a captcha or an API key), so that address has no UTxO yet. Paste the faucet address into the faucet, then the same page below will show the balance.

Hosted page: `docs/index.html`, served against preprod Koios. No API key.

Unapplied blueprint hashes, from `on-chain/plutus.json`:

| Validator | Hash |
| --- | --- |
| `giftcard.gift_card` | `876dbae38b2798316a0e0286c927477721d3cf0d8d035069a1964779` |
| `giftcard.redeem` | `8852c93eced77bf2f47bf8dcfae478e32556b98df0533235f8cf7655` |
| `receipt.receipt` | `80f0c421e3039808618426135ffde5a5818dc3b77e6d772b440b45db` |

A desk can charge a fee to lock an invoice at the receipt address until a date, then release it to the beneficiary. That fee is the business.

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
