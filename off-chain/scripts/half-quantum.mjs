#!/usr/bin/env node
/**
 * Half-quantum cross-chain pair.
 * Cardano side: blake2b-256 of the recovery payload (the Winternitz digest).
 * Midnight side: keccak-256 of that digest bound to the vault id.
 * Prints no seed. Does not submit.
 */
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";

const firewall = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
const vaultId = hexToBytes(firewall.padEnd(64, "0").slice(0, 64));

function recoveryPayload(beneficiary, lovelace, start, index) {
  return hexToBytes(
    "00" +
      "00" +
      "01" +
      beneficiary +
      lovelace.toString(16).padStart(16, "0") +
      start.toString(16).padStart(16, "0") +
      index.toString(16).padStart(2, "0"),
  );
}

const beneficiary = "82151cd1ad5cbb20bfc28c4fb6d43788de1b54cb9123ddc17ea146a5";
const payload = recoveryPayload(beneficiary, 12_000_000, 1_797_197_014_000, 0);
const keelDigest = blake2b(payload, { dkLen: 32 });
const midnightBound = keccak_256(new Uint8Array([...vaultId, ...keelDigest]));

if (bytesToHex(keelDigest) === bytesToHex(midnightBound)) {
  throw new Error("the two hashes must differ");
}

console.log(
  JSON.stringify(
    {
      stage: "half-quantum",
      whatItIs:
        "Hash-based authorization crosses. Cardano checks Winternitz over blake2b. Midnight stores keccak of that digest bound to the vault id.",
      whatBecomesPostQuantum:
        "When Cardano ships a lattice verify and Midnight ships a lattice or hash-based proof, the same digest slot accepts that signature. The chains have not upgraded.",
      keelDigest: bytesToHex(keelDigest),
      midnightBound: bytesToHex(midnightBound),
      firewall,
      notABridge: true,
      notOnChainLattice: true,
    },
    null,
    2,
  ),
);
