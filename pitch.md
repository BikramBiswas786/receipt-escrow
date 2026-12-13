# Pitch

## One sentence

Keel is an open-source Cardano vault kit: a hash-locked envelope, and a Winternitz one-time vault that can pay a script instead of an Ed25519 key.

## Who has the problem

A treasury that does not want a lock named only after today's signature key. The shield keeps a Keccak commitment and binds the payout. The WOTS vault verifies a hash-based signature and refuses a classical key output when `require_script` is set.

## Price

No on-chain fee. Enterprises fork open validators rather than pay basis points. The core (validators, CLI, the three SDK calls) is Apache-2.0, same as the scaffold. Paid adapters (KMS, hosted state for one-time keys, attestation reports) are not built. An earlier 0.5% figure was never in a script and is withdrawn.

## What is live, and what is not

Live on Cardano preprod:

- Shield, 15 tADA, output bound, until 2026-12-27 19:27 UTC. Reference script on the output.
- Seal, 20 tADA, same payout rule, until 2026-12-27 19:28 UTC.
- WOTS vault, 20 tADA, hash-based claim, pays its own script, until 2026-12-27 19:48 UTC. Reference script on the output.

`just test-on-chain` is 45 checks, 0 failures.

Not live: mainnet, an external audit, ML-DSA, a KMS adapter, a hosted relayer. The WOTS message is one byte so the script fits Plutus. It is one-time. It is not a lattice signature.

## What a reviewer should not be told

Do not say the shield is post-quantum. Its key path is Ed25519. Do not say the WOTS vault is ML-DSA. Do not say the script charges a fee.