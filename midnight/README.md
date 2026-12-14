# Midnight circuit

`keel_heartbeat.compact` compiles with Compact toolchain 0.37.0 (language 0.29.0, commit `60d8bf030`). It is not deployed, and it is not a Nightstream circuit.

The compiler wrote two proving keys. `provePrivateHeartbeat.prover` is about 11 MB, so the keys are not in git. What is committed is the generated interface and the compiler stamp:

- [compiled/contract/index.d.ts](compiled/contract/index.d.ts)
- [compiled/compiler/contract-info.json](compiled/compiler/contract-info.json)
- the two verifier keys under `compiled/keys/`

`provePrivateHeartbeat` checks a private seed against `vaultId` and increments `attestations`. `noteLeaf` sets one of four Booleans. Compact 0.29 has no shift operator, and `&` is not an expression operator, so this is not a bitmask. Those four flags are not the Cardano used-mask and not the EVM `usedMask`. Nothing in this file reads the preprod datum or checks a Winternitz signature.

```bash
compact update 0.37.0
compact compile midnight/keel_heartbeat.compact midnight/compiled
```

Nightstream, as of December 2026, is Midnight's post-quantum proving research. It is not a Keel integration. Midnight's own note says today's signatures are still classical.
