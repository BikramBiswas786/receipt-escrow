# Treasury firewall

`on-chain/validators/firewall.ak`, `on-chain/validators/sponsor.ak`, `on-chain/lib/wots256.ak`, `on-chain/lib/fewtime.ak`.

Keel’s entry for a treasury is not a post-quantum product. Primary signers withdraw only while they keep checking in. After silence, one unused hash-based leaf can pay the beneficiary or re-arm the vault. The leaf signs a 32-byte digest of that action. There is no protocol fee.

The 1-byte vault in [wots.md](wots.md) is an earlier cost probe. It cannot bind a payout. This script replaces it for that job.

## What is signed

Cardano’s transaction id commits to the redeemers, so a signature carried inside the redeemer cannot cover `tx.id`. The script rebuilds the digest and checks the signature against that:

- tag `0x00` for a recovery, `0x01` for a reset
- chain id, 1 byte. Cardano is `0`. The EVM verifier uses `1`. A signature for one does not verify on the other
- beneficiary credential (`0x00` + verification-key hash, or `0x01` + script hash)
- lovelace of this input, 8 bytes, big-endian
- validity start, POSIX milliseconds, 8 bytes
- leaf index, 1 byte
- reset also binds the next heartbeat tip, the next deadline, and the new heartbeat count

Hash is blake2b-256. Winternitz uses w = 16: 64 nibbles plus a 3-nibble checksum, 67 chains. Verification walks each chain from head to tail. It does not index a list of 67 elements. A full check is about 1.15B CPU and 3.6M memory, under the preprod cap.

Keccak was measured and did not fit that cap, so the signature stayed blake2b-256. `evm/KeelFirewall.sol` checks the same walk on chain 1, with the amount in wei and `start` checked against `block.timestamp`. Foundry accepts the chain-1 signature and rejects the chain-0 signature. One `recover` measured 3,931,982 gas. The contract is not deployed, and it does not share the preprod used-mask. See [cross-chain.md](cross-chain.md).

The cold-path signature check is `on-chain/lib/cold.ak`. The firewall calls `accepts`. That module is Winternitz. Replacing it would be a different verifier. This repository does not contain ML-DSA.

## Datum

One unparameterized script. The authorizer lives in the datum, so every treasury can share one script hash and one CIP-33 reference script.

`Firewall`: family, version, authorizer credential, `silent_commit`, heartbeat tip, heartbeats left, recovery root, used-mask, beneficiary credential, `require_script`.

`silent_commit` is `blake2b-256(u64be deadline || 32-byte salt)`. The salt is revealed in the redeemer. A salt that is already public does not hide the deadline. The live preprod datum still stores the raw deadline. This commitment is source only.

Family must be non-empty and version at least 1. With `require_script`, the beneficiary must be a script. A verification key is refused.

## Actions

Heartbeat, while the transaction's upper bound is finite and at or before the revealed deadline. The lower bound is chosen by the spender and can be backdated, so it does not prove the hot path is still open. A transaction with no finite upper bound is valid forever and is refused. The reveal hashes to the current tip. The new deadline is after the current one, after `start`, and at most 90 days ahead. The same lovelace and tokens come back to this script with the tip, the countdown, and a new commitment.

Withdraw, under the same upper-bound rule. A backdated lower bound with no upper bound is refused. `is_authorized` from ContractsLibrary runs unmodified. The input value is paid exactly to the beneficiary.

Recover, only once `start` is at or after the revealed deadline. The leaf index must be clear in the used-mask, the public key must sit in the 16-leaf Merkle tree (four siblings), and `cold.accepts` must accept the recovery digest. Exact payment, including tokens.

Reset, same silence rule and the same one-time leaf. It sets a new tip, a new deadline commitment inside the 90-day window, and 1 to 64 heartbeats, and it sets the used bit. The value stays in the vault.

## Fee

`sponsor.ak` is parameterized by the firewall script hash. It may be spent only in a transaction that also spends that firewall. It must send itself back at least its own lovelace minus 2 ADA, and it must return every token. The treasury input is not the fee input.

Cardano still requires a verification-key collateral UTxO. That output is dust. It is not the vault. This script does not claim otherwise.

## Keys

Off-chain, `firewall-lib.mjs` derives each chain secret as blake2b(master || leaf || chain). A 2-of-3 Shamir split over GF(256) breaks the master seed. `firewall-cli.mjs ceremony` is labeled software. It rebuilds from two shares inside this process and prints only the public root, tip, and leaf ids. A counter advances by one and refuses a repeated leaf. `firewall-cli.mjs pkcs11` throws if `KEEL_PKCS11_MODULE` is unset or does not load, and it does not sign with the software keys.

This is not an HSM. The seed is in process memory on the software path. Do not describe it as FIPS 140-3, NIST SP 800-208 certification, SOC2, YubiHSM, or a hosted KMS.

## Preprod

Deployed 2026-12-13. The reference script on the firewall output hashes to the payment credential. The deployed script still uses the lower bound for the hot path, stores the deadline in the datum, and has four leaves. None of the source changes below are on that UTxO. A rebuild of the current source hashes to `6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201`.

| | |
| --- | --- |
| Firewall hash | `769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4` |
| Firewall address | `addr_test1wpmfxupj02pkjekspyu5xuwnfxtgk5waf80e8nvcdrntfaq9lmttp` |
| Sponsor hash | `82151cd1ad5cbb20bfc28c4fb6d43788de1b54cb9123ddc17ea146a5` |
| Deploy | [`9772a519…`](https://preprod.cardanoscan.io/transaction/9772a5196523c0d8e62836a0d6a4d0f4b4093384cfe422a1b218ffb733e05102) |
| Heartbeat | [`7a0a1ac5…`](https://preprod.cardanoscan.io/transaction/7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879) |
| Recovery | [`1bc298b9…`](https://preprod.cardanoscan.io/transaction/1bc298b932a948ec2480b9ce640d4bd4dd1a179b159f5badd567728e4f7edf7e) |

The heartbeat spent a 25 tADA vault and put the same 25 tADA back. The sponsor input dropped by 1.5 tADA. The network fee on that transaction was 0.298 tADA. Silence on that vault now runs to 2026-12-27 21:23 UTC.

The recovery spent a 12 tADA vault whose deadline was already past. It paid exactly 12 tADA to the sponsor script. Leaf 0 of that vault is spent. The network fee was 0.974 tADA, taken from the sponsor budget, not from the 12 tADA.

An earlier deploy locked outputs at Mesh’s unwrapped script hash (`6625d23b…`). That is not a valid Plutus witness. Those outputs are not this vault. Do not try to spend them.

Machine-readable copy: [evidence/firewall-preprod.json](../evidence/firewall-preprod.json).
