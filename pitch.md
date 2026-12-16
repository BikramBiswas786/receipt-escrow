# Pitch

## One sentence

Keel is a dead-man switch for a Cardano treasury: signers withdraw only while they check in, and after silence one unused hash-based leaf recovers the funds to a script.

## Who has the problem

A DAO or a fund that has already lost a signer, not a buyer waiting for a quantum computer. The firewall is the product. The hash-based leaf is the recovery path that does not depend on the missing Ed25519 key. It is not the thing being sold as post-quantum cryptography.

## Price

No on-chain fee. Enterprises fork the validators. The core is Apache-2.0, same as the cardano-init scaffold. A paid KMS, a hosted relayer, and an attestation service are not built. An earlier 0.5% figure was never in a script and is withdrawn.

## What is live, and what is not

Live on Cardano preprod:

- Firewall, script `76937032…`. Deploy [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102), heartbeat [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879), recovery [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e). The 25 tADA vault did not pay the fee. The 12 tADA recovery paid a script, not a key. Reference script hash equals the payment credential.
- Shield, 15 tADA, output bound, until 2026-12-27 19:27 UTC.
- Seal, 20 tADA, same payout rule, until 2026-12-27 19:28 UTC.
- A 1-byte WOTS probe, 20 tADA. It is not the firewall. It does not bind a recipient.

The scaffold is in `archive/` and is not the current `aiken check`. The last full run before that move was 74 checks, 0 failures. `forge test` is 19 tests. One BLAKE2b chain-1 `recover` measured 3,931,982 gas. The keccak `verifyRecover` measured 141,288 gas. The routed keccak `recover` measured 234,622 gas. Not deployed on an EVM.

A local software 2-of-3 share split prints a public custody view and does not print the seed: `node off-chain/scripts/firewall-cli.mjs ceremony`. `pkcs11` refuses without a module. That refusal is not an HSM.

Not live: mainnet, an external audit, ML-DSA, a quantum-safe ledger, FIPS 140-3, NIST SP 800-208 certification, SOC2, YubiHSM, AWS KMS, a hosted relayer, an Ethereum deployment, a Midnight deployment. The 25 tADA vault is still `76937032…`. Source hash `6a952eb4…` is not that UTxO. `evm/KeelFirewall.sol` verifies a chain-1 blake2b signature under `forge test` and rejects the chain-0 signature. It is not deployed. Collateral is still a verification-key UTxO.

## What a reviewer should not be told

Do not say Keel is a post-quantum migration product. Do not say the firewall is ML-DSA. Do not say the 1-byte vault binds a transaction. Do not say the script charges a fee. Do not say the collateral key is the vault. Do not say one ceremony governs Cardano and Ethereum. The hashes differ.