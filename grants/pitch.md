# Quantum Migration Shield

Draft. Not submitted. Not mainnet.

## Problem

Ed25519 and ECDSA treasuries can be recorded now and opened later if a quantum computer runs Shor's algorithm. Cardano CIP-0206, Ethereum EIP-8141, and a Midnight lattice verifier are not on the live ledgers.

## What runs today

Keel is a Cardano preprod dead-man vault. While signers check in, the hot path is Ed25519. After silence, one unused Winternitz leaf over BLAKE2b-256 recovers the funds. Q-VITRN is the Midnight asset layer: a Keccak-256 preimage plus an Ed25519 intent. The Compact proof is an elliptic-curve zk-SNARK.

The link is `midnightBound = keccak256(pad32(firewallHash) || keelDigest)`. The live value is `08a36527c0e57804c42e126e2a9bffddb0379e0058898277e8bf3bd99d400fe4`, packed as Word 9 of a Mode 1 intent. The intent was not submitted. Mode 1 `f125cd8d…` was not edited.

## Traction

| Item | Record |
|---|---|
| Midnight Preview evidence | `found 111, missing 0` |
| Cardano lock | `75819d84…` |
| Cardano recover | `02b499a7…`, confirmed on Koios |
| Standing 25 tADA | alive until 2026-12-27 |
| Standing 21 tADA hold | alive until 2026-12-30 |
| MIP | [#462](https://github.com/midnightntwrk/midnight-improvement-proposals/pull/462), open |
| ML-DSA-65 | off-chain custody only |

## What funding builds

A guardian that will not reuse a Winternitz leaf after a crash. A watchtower that broadcasts a recovery only after silence, with the sponsor paying the fee. A browser page that shows both vaults next to the Midnight contracts. An external review of the hash path.

This is not an on-chain lattice verifier and not a token bridge.
