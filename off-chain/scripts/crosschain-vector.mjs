#!/usr/bin/env node
/**
 * Shows that one ceremony does not produce one signature for three chains.
 *
 * The live Cardano firewall hashes with blake2b-256. An EVM contract has
 * keccak256. The two digests of the same payload differ. No secret is printed.
 */
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";
import { createVaultKeys, publicView, recoverDigest } from "./firewall-lib.mjs";

const keys = createVaultKeys(8);
const pub = publicView(keys);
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
const keccakOfSameBytes = bytesToHex(keccak_256(payload));
const blakeOfSameBytes = bytesToHex(blake2b(payload, { dkLen: 32 }));

if (blakeOfSameBytes !== cardanoDigest) {
  throw new Error("local blake2b does not match recoverDigest");
}

console.log(
  JSON.stringify(
    {
      liveCardanoHash: "blake2b-256",
      evmNativeHash: "keccak-256",
      sameSignature: false,
      why: "The preprod vault signs a blake2b digest. Keccak of the same bytes is a different digest. An EVM keccak verifier will not accept the Cardano signature.",
      cardanoRecoverDigest: cardanoDigest,
      keccakOfSamePayload: keccakOfSameBytes,
      recoveryRoot: pub.recoveryRoot,
      heartbeatsRemaining: pub.heartbeatsRemaining,
      targets: {
        cardano: "on-chain/validators/firewall.ak (live, blake2b)",
        ethereum: "evm/KeelFirewall.sol (sketch, keccak, not deployed)",
        midnight: "midnight/keel_heartbeat.compact (sketch, not compiled)",
      },
    },
    null,
    2,
  ),
);
