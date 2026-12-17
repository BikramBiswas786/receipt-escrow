# Manual steps — owner only

These are the steps this environment cannot finish. The source branch is already `main`. Do not recreate `feat/grant-readiness`. Do not commit on `gh-pages`.

Nothing below asks you to paste a seed, a mnemonic, or a wallet key into GitHub.

## 1. Confirm the default branch

1. Open https://github.com/BikramBiswas786/receipt-escrow
2. The branch menu must say `main`.
3. If it still says `master`, go to Settings → General → Default branch → switch to `main`.

`master` and `feat/grant-readiness` are retired pointers. `main` contains both histories. `gh-pages` is the generated guide, not a second codebase.

## 2. Turn on GitHub Pages

The Pages API returns 404 for this repo. The workflow can push `gh-pages`, but GitHub will not serve it until Pages is enabled.

1. Settings → Pages.
2. Build and deployment → Deploy from a branch.
3. Branch: `gh-pages`. Folder: `/ (root)`.
4. Save.

The public URL is then https://bikrambiswas786.github.io/receipt-escrow/

The live product site that already answers is https://keel-preprod.netlify.app (Netlify, from `netlify.toml`). That is a different host. Enabling GitHub Pages does not replace it.

If Settings → Pages offers “GitHub Actions” instead of a branch, choose that only after the `pages` workflow on `main` is green. The workflow already falls back to the `gh-pages` branch when Actions Pages is refused.

## 3. GitHub Actions secrets

The current `pages` workflow uses only `secrets.GITHUB_TOKEN`. GitHub provides that automatically. No custom Actions secret is required for the guide to publish.

This environment’s token cannot list or write Actions secrets (HTTP 403). If you later add a submit job, put keys in Settings → Secrets and variables → Actions. Never in git.

| Name | Needed today | Where it belongs |
| --- | --- | --- |
| `GITHUB_TOKEN` | Yes, automatic | Do not create it |
| `BLOCKFROST_PROJECT_ID` | No. Public Koios is enough to read | Local `off-chain/.env.local` only if you want Blockfrost |
| `DEMETER_API_KEY` | No, unless you submit through Demeter | Local `off-chain/.env.local` |
| `MNEMONIC` | Never in GitHub | Local `off-chain/.env.local` on the machine that signs. Testnet only |

Copy [off-chain/.env.example](../off-chain/.env.example) to `off-chain/.env.local`. That file is gitignored.

## 4. What is still not a funding claim

Say these limits in any grant form. They are still true on `main`.

- Not mainnet. Preprod and Preview only.
- Not a bridge. Midnight stores a hash and does not check the Cardano transaction.
- Not end-to-end post-quantum. The Cardano hot path is Ed25519. The Compact proof is an elliptic-curve zk-SNARK. ML-DSA-65 is off-chain custody.
- The next continuity lock and the next fee sponsor are source only. The live continuity script still opens with the published preimages.
- Do not move the live continuity outputs from this guide. That needs the owner key and a destination, on a machine that holds them. They are not in git.

Grant drafts: [grants/](../grants/).
