# Try Keel

Ten minutes. You do not install a compiler, you do not send a transaction, and you do not paste a seed.

## If you only want to look

1. Open the hosted page (the form field "Hosted website URL") or run `just frontend` in this repository and open `http://127.0.0.1:8080/`.
2. Press **Read preprod**. The page calls public Koios. No API key.
3. You should see the script address holding both outputs: 5 tADA, already open, and 20 tADA, closed until 2026-12-27 17:14 UTC.
4. Open either transaction on the preprod explorer. The 5 tADA output carries the reference script and an inline datum. The datum's first field is the claim hash.

That is the whole spectator path.

## If you are a developer

Needs Node.js 22 and `just`. Aiken is only required for `just test-on-chain`.

```bash
git clone https://github.com/BikramBiswas786/receipt-escrow.git
cd receipt-escrow
just test-on-chain
```

Expected last line: `16 checks, 0 errors, 0 warnings`.

The nine Keel checks are named in the [README](../README.md) table. C1 and C2 accept. R1 through R7 refuse. A refusal that starts passing is a real finding.

`just test` also runs the MeshJS unit tests that came with cardano-init. They do not submit.

To point the page at your own provider, copy `off-chain/.env.example` and set `KOIOS_URL` or `BLOCKFROST_PROJECT_ID`. The shipped page does not need either.

## If you want to lock your own

Not part of the ten minutes. You need a preprod wallet with tADA, and you must not commit the preimage.

1. `just build-on-chain` writes `blueprint/plutus.json`.
2. Apply the seal validator to your authorizer credential (constructor 0, your payment key hash). The script used on preprod is already applied. Its address is in the README.
3. Build a transaction that pays the script address at least 2 ADA, with an inline datum of three fields: Keccak-256 of a preimage you keep, the beneficiary key hash, and `unlock_after` in POSIX milliseconds.
4. Submit to preprod. Read it back with the page.

`off-chain/scripts/deploy-seal.mjs` and `off-chain/scripts/lock-held.mjs` are the scripts that produced the two outputs in the evidence file. They read a wallet from a path outside the repository. They will not run on a fresh clone, and they should not.

## What you should not expect

The page cannot spend. Spending needs a signature and, for the held lock, a preimage that is not published. Cardano preprod is not mainnet. Nothing on this page moves real ADA.
