# Pitch

## One sentence

Keel locks a payment until a date. The claim is a hash, and the spend must pay the beneficiary named when the lock was created.

## Who has the problem

A treasury or a payroll that locks a payment to a verification-key hash. The key scheme on Cardano is Ed25519. The hash is a second way to release that same payment to the same beneficiary, without that key. It is not a replacement for the key, and it is not a lattice check.

## Price

No protocol fee. The script does not take a cut. An earlier draft of this page priced the lock at 0.5%. That charge was never in the validator, and it is withdrawn.

## What is live, and what is not

Live on Cardano preprod: one shield script, parameterized only by the authorizer, locking 15 tADA until 2026-12-27 19:27 UTC. The reference script is on that output. A seal with the same payout rule locks 20 tADA until 2026-12-27 19:28 UTC. `just test-on-chain` is 37 checks, 0 failures, including a preimage that pays the wrong address, a short payment, a split, and a kept native token.

Not live: mainnet, an external audit, a lattice check, a phone wallet. Earlier preprod locks, made before the output check, are still on chain and are not this script. Do not reveal a preimage against those.

## What a reviewer should not be told

Do not say the hash makes the lock post-quantum. The key path is Ed25519, and after the date that path is sufficient. Do not say the script charges 0.5%. It does not.
