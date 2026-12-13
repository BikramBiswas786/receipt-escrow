# Keel self-review

This is a review by the author against the spec. It is not an external audit, and it should not be described as one.

## What was checked

The spend validator in `on-chain/validators/seal.ak`, the applied preprod script, and the two locked outputs in `evidence/preprod-keel.json`.

`just test-on-chain` on 13 Dec 2026: 29 checks, 0 failures. Thirteen are the shield (family, issuer, version, authorizer). Nine are the earlier seal. The other seven are the cardano-init gift card and the scaffold deadline receipt.

## Findings, in the order a reviewer will ask

1. The preimage path ignores the beneficiary. That is specified (C2). Anyone who learns the preimage can claim after the date. The held lock's preimage is not in the repository. The 5 tADA output uses the test string `migration-seal`, so that output is a public demonstration, not a secured position.

2. The script does not check outputs. A successful spend can pay anyone. There is no "repay the lender first" rule, because Keel is not a loan. A stream or a partial withdraw would be a different validator.

3. Two Keel inputs in one transaction are checked separately, each against its own datum. There is no shared "batch price". Do not describe this as a batcher.

4. `unlock_after` is compared to the validity lower bound in POSIX milliseconds. A transaction with no finite lower bound fails the `expect`. That is R-adjacent: an omitted bound is a refusal, covered by the crash of that `expect`, not by its own named check.

5. The authorizer is a compile-time parameter. Rotating it means a new script address and a new lock. The live parameter is a single payment key, not an M-of-N script. ContractsLibrary can take a script credential. This deployment does not.

6. Keccak-256 is available as an Aiken builtin and costs more than Blake2b-256. It was chosen because the commitment then matches the hash a migration desk already uses off Cardano. It does not make the ledger post-quantum.

7. The reference script sits on the 5 tADA output. The 20 tADA output does not repeat it. A later spend can reference the first output.

## Not claimed

No mainnet deployment. No third-party audit. No formal proof in Lean. No property tests beyond the nine unit checks. The devnet path from cardano-init is in the scaffold and was not the preprod evidence.
