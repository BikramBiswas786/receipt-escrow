#!/usr/bin/env node
/**
 * Public parity check. Prints no seed.
 *
 * sameSignature is true only for the blake2b digest, the 67-chain walk, and
 * the height-2 Merkle path. forge test is the EVM execution of that check.
 * Keccak of the same bytes is still a different digest. The preprod used-mask
 * is not the EVM usedMask. A 0x0002 domain tag does not match.
 */
import { readFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";
import { recoverDigest } from "./firewall-lib.mjs";

const beneficiary = "82151cd1ad5cbb20bfc28c4fb6d43788de1b54cb9123ddc17ea146a5";
const lovelace = 12_000_000;
const start = 1_797_197_014_000;
const index = 0;

const cardanoDigest = recoverDigest(beneficiary, lovelace, start, index);
const payload = hexToBytes(
  "00" +
    "01" +
    beneficiary +
    lovelace.toString(16).padStart(16, "0") +
    start.toString(16).padStart(16, "0") +
    index.toString(16).padStart(2, "0"),
);
const blakeOfSameBytes = bytesToHex(blake2b(payload, { dkLen: 32 }));
const keccakOfSameBytes = bytesToHex(keccak_256(payload));
if (blakeOfSameBytes !== cardanoDigest) {
  throw new Error("local blake2b does not match recoverDigest");
}

const sol = readFileSync(new URL("../../evm/ParityVector.sol", import.meta.url), "utf8");
const baked = sol.match(/bytes32 internal constant DIGEST = hex"([0-9a-f]{64})"/);
if (!baked || baked[1] !== cardanoDigest) {
  throw new Error("evm/ParityVector.sol is stale; rerun scripts/parity-vector.mjs");
}

const tagged = hexToBytes(
  "00" +
    "02" +
    beneficiary +
    lovelace.toString(16).padStart(16, "0") +
    start.toString(16).padStart(16, "0") +
    index.toString(16).padStart(2, "0"),
);
const domainSeparated = bytesToHex(blake2b(tagged, { dkLen: 32 }));

console.log(
  JSON.stringify(
    {
      liveCardanoHash: "blake2b-256",
      evmVerifierHash: "blake2b-256",
      sameSignature: true,
      whatSameMeans:
        "firewall-lib produced a 67-chain blake2b signature. forge test accepted it in KeelFirewall.sol, and rejected a wrong amount, a swapped sibling, and a second use. The Aiken demo signature walked to the same key id.",
      cardanoRecoverDigest: cardanoDigest,
      keccakOfSamePayload: keccakOfSameBytes,
      keccakWouldVerify: false,
      domainTag0x0002Digest: domainSeparated,
      domainSeparatedDigestMatches: false,
      sharedSpentMask: false,
      oneCeremonyGovernsBothLiveChains: false,
      whyNot:
        "The preprod vault was not changed and this contract is not deployed. Each chain keeps its own used-mask. There is no bridge.",
      targets: {
        cardano: "on-chain/validators/firewall.ak (live, blake2b, 4 leaves)",
        ethereum: "evm/KeelFirewall.sol (forge test, not deployed)",
        midnight: "midnight/keel_heartbeat.compact (compiled, not deployed, does not verify this signature)",
      },
    },
    null,
    2,
  ),
);
