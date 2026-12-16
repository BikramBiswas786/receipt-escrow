# Try Keel

Ten minutes. You do not install a compiler, you do not send a transaction, and you do not paste a seed.

## If you only want to look

1. Open the hosted page (the form field "Hosted website URL") or run `just frontend` in this repository and open `http://127.0.0.1:8080/`.
2. Press **Read preprod**. The page calls public Koios. No API key.
3. You should see the firewall holding 25 tADA, a heartbeat and a recovery on preprod, plus the older shield (15 tADA, closed until 2026-12-27 19:27 UTC) and seal (20 tADA, closed until 2026-12-27 19:28 UTC).
4. Open the shield transaction on the preprod explorer. That output carries the reference script and an inline datum. The fourth field is the claim hash. The older locks on this page are a previous script. Their preimage path does not bind the output.

That is the whole spectator path.

## If you are a developer

Needs Node.js 22 and `just`. Aiken is only required for `just test-on-chain`.

```bash
git clone https://github.com/BikramBiswas786/receipt-escrow.git
cd receipt-escrow
just test-on-chain
```

The scaffold validators are in `archive/` and are not compiled by this command. The historical full tree, before that move, ended `74 checks, 0 errors, 0 warnings`. Do not treat 74 as the count of the active directory.

The Keel checks are named in the [README](../README.md) table. A refusal that starts passing is a real finding. The ones that matter for the mempool copy are `shield_refuses_preimage_to_other`, `shield_refuses_short_pay`, `shield_refuses_split_away`, and `seal_refuses_preimage_redirect`.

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
