# Keel self-review

This is a review by the author against the spec. It is not an external audit, and it should not be described as one.

## What was checked

`archive/on-chain/validators/shield.ak`, `archive/on-chain/validators/seal.ak`, and the preprod locks in `evidence/preprod-keel.json`.

`just test-on-chain` on 13 Dec 2026, after the output check: 37 checks, 0 failures. Twenty are the shield. Ten are the seal. Seven are the cardano-init gift card and the scaffold deadline receipt.

## What changed after the first preprod locks

The first shield and the first seal did not read `tx.outputs`. A preimage in the mempool could be copied into a transaction that paid the copier. Those UTxOs are still on preprod. They are listed in the evidence file as previous, and they are not the entry.

The current validators refuse that copy. `releases_to` requires the script input's lovelace, and every other token on it, on outputs whose payment credential is the beneficiary. The checks are `shield_refuses_preimage_to_other`, `shield_refuses_short_pay`, `shield_refuses_split_away`, `shield_refuses_key_redirect`, `shield_refuses_kept_token`, and `seal_refuses_preimage_redirect`.

Family, issuer, and version are no longer script parameters. One authorizer, one script hash. An empty family, a version below 1, and an issuer that is not the authorizer key are refused. A different non-empty family is a label, and `shield_opens_with_other_family_label` records that.

The 0.5% price in an earlier draft was never collected by the script. It has been removed from the pitch and the README.

## What is still true, and is not fixed by the payout

1. `ByKey` is Ed25519. After `unlock_after`, a forgery of the beneficiary key spends the output. The hash path does not close that path. An OR takes the security of the weaker branch. Keccak-256 does not make this post-quantum.

2. The payout binds the destination to the beneficiary key. It does not bind it to a key the forger does not have. A quantum forgery of that key receives the funds at that address and spends them next.

3. The authorizer on preprod is one payment key, not an M-of-N script. Rotating it is a new script address.

4. A script-credential authorizer does not also pin `datum.issuer`, because a script hash is not a verification key. This deployment does not use that branch.

5. Two inputs in one transaction are checked separately. There is no batch price.

6. `unlock_after` is compared to a finite validity lower bound, in POSIX milliseconds. A transaction with no finite lower bound fails the `expect`.

## Not claimed

No mainnet deployment. No third-party audit. No lattice verification. No protocol fee. The earlier locks are not this validator.
