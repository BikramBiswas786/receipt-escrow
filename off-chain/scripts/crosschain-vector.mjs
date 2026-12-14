#!/usr/bin/env node
/**
 * Public parity check. Prints no seed.
 *
 * A Cardano signature and an EVM signature are not the same bytes. The digest
 * starts with tag, then a chain id (0 Cardano, 1 EVM). forge test is the EVM
 * execution. Keccak of the same bytes is still a different digest. The preprod
 * used-mask is not the EVM usedMask. There is no bridge.
 */
import { readFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";
import { recoverDigest, CHAIN_CARDANO, CHAIN_EVM } from "./firewall-lib.mjs";

const beneficiary = "82151cd1ad5cbb20bfc28c4fb6d43788de1b54cb9123ddc17ea146a5";
const lovelace = 12_000_000;
const start = 1_797_197_014_000;
const index = 0;

function payload(chain) {
  return hexToBytes(
    "00" +
      chain.toString(16).padStart(2, "0") +
      "01" +
      beneficiary +
      lovelace.toString(16).padStart(16, "0") +
      start.toString(16).padStart(16, "0") +
      index.toString(16).padStart(2, "0"),
  );
}

const cardanoDigest = recoverDigest(beneficiary, lovelace, start, index, CHAIN_CARDANO);
const evmDigest = recoverDigest(beneficiary, lovelace, start, index, CHAIN_EVM);
if (cardanoDigest === evmDigest) throw new Error("chain id did not change the digest");
if (bytesToHex(blake2b(payload(CHAIN_CARDANO), { dkLen: 32 })) !== cardanoDigest) {
  throw new Error("cardano payload does not match recoverDigest");
}
if (bytesToHex(blake2b(payload(CHAIN_EVM), { dkLen: 32 })) !== evmDigest) {
  throw new Error("evm payload does not match recoverDigest");
}

const keccakOfEvm = bytesToHex(keccak_256(payload(CHAIN_EVM)));
if (keccakOfEvm === evmDigest) throw new Error("keccak matched blake2b");

const sol = readFileSync(new URL("../../evm/ParityVector.sol", import.meta.url), "utf8");
const baked = sol.match(/bytes32 internal constant DIGEST = hex"([0-9a-f]{64})"/);
const bakedCardano = sol.match(/bytes32 internal constant CARDANO_DIGEST = hex"([0-9a-f]{64})"/);
if (!baked || baked[1] !== evmDigest || !bakedCardano || bakedCardano[1] !== cardanoDigest) {
  throw new Error("evm/ParityVector.sol is stale; rerun scripts/parity-vector.mjs");
}
if (!sol.includes("PROOF_3")) throw new Error("parity vector is not a 4-sibling proof");

console.log(
  JSON.stringify(
    {
      liveCardanoHash: "blake2b-256",
      evmVerifierHash: "blake2b-256",
      sameSignature: false,
      replayableAcrossChains: false,
      whatSameMeans:
        "The walk is the same 67-chain blake2b Winternitz check. The digest includes a chain id, so the chain-0 signature does not verify on chain 1. forge rejects that signature, a wrong amount, a damaged sibling, a second use, and a timestamp outside start/1000 plus one hour.",
      cardanoRecoverDigest: cardanoDigest,
      evmRecoverDigest: evmDigest,
      keccakOfEvmPayload: keccakOfEvm,
      keccakWouldVerify: false,
      sharedSpentMask: false,
      leafCount: 16,
      proofLength: 4,
      oneCeremonyGovernsBothLiveChains: false,
      whyNot:
        "The preprod vault was not changed and this contract is not deployed. Each chain keeps its own used-mask. There is no bridge. 12000000 lovelace is not a valid chain-1 signature.",
      targets: {
        cardano: "on-chain/validators/firewall.ak (source, chain 0, 16 leaves; live vault is still the older script)",
        ethereum: "evm/KeelFirewall.sol (forge test, chain 1, not deployed)",
        midnight: "midnight/keel_heartbeat.compact (compiled, not deployed, does not verify this signature)",
      },
    },
    null,
    2,
  ),
);
