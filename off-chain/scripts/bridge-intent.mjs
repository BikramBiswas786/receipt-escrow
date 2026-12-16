#!/usr/bin/env node
/**
 * Pack the live Keel recovery into one receipt.
 * Reads evidence/usable-open.json, checks the Cardano tx on Koios,
 * recomputes midnightBound, and places it in Word 9 (data) of a
 * 13-word Mode 1 intent. Does not spend. Does not change a script hash.
 *
 * The Cardano check is indexer-attested (Koios). It is not a trustless
 * light client. Compact has no blake2b, so it cannot check an Ouroboros header.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";

const FIREWALL = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
const MODE1 = "f125cd8d14d0d13f43e779508ad74a026401c123f09e7493de87a94122a8561c";
const evidencePath = new URL("../../evidence/usable-open.json", import.meta.url);
const outPath = new URL("../../evidence/unified-crosschain-receipt.json", import.meta.url);

function pad(text) {
  const raw = new TextEncoder().encode(text);
  if (raw.length > 32) throw new Error("pad overflow");
  const out = new Uint8Array(32);
  out.set(raw);
  return out;
}
function concat(...parts) {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}
function wordOf(value) {
  const out = new Uint8Array(8);
  new DataView(out.buffer).setBigUint64(0, BigInt(value), true);
  return keccak_256(out);
}
function midnightBound(firewallHash, digestHex) {
  const vault = hexToBytes(firewallHash.padEnd(64, "0").slice(0, 64));
  return bytesToHex(keccak_256(concat(vault, hexToBytes(digestHex))));
}

const open = JSON.parse(readFileSync(evidencePath, "utf8"));
const bound = midnightBound(FIREWALL, open.keelDigest);
if (bound !== open.midnightBound) {
  throw new Error(`midnightBound mismatch computed ${bound} file ${open.midnightBound}`);
}

const status = await fetch("https://preprod.koios.rest/api/v1/tx_status", {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({ _tx_hashes: [open.recover, open.lock] }),
}).then((res) => res.json());
const confirmed = Object.fromEntries(status.map((row) => [row.tx_hash, row.num_confirmations > 0]));
if (!confirmed[open.recover] || !confirmed[open.lock]) {
  throw new Error("Koios has not confirmed the lock or the recovery");
}

const data = hexToBytes(bound);
const words = [
  ["domain", pad("qvitrn-hybrid-3")],
  ["chain", pad("midnight-preview")],
  ["contract", hexToBytes(MODE1)],
  ["account", pad("keel-recovery")],
  ["asset", pad("qvitrn")],
  ["kind", pad("data")],
  ["state", pad("state-0")],
  ["recipient", new Uint8Array(32)],
  ["data", data],
  ["op", pad("data-set")],
  ["amount", wordOf(0)],
  ["nonce", pad("nonce-0")],
  ["nextKey", new Uint8Array(32)],
];
if (words.length !== 13) throw new Error("Mode 1 intent is 13 words");
if (bytesToHex(words[8][1]) !== bound) throw new Error("Word 9 is not midnightBound");
const intent = bytesToHex(keccak_256(concat(...words.map(([, bytes]) => bytes))));

const receipt = {
  schema: "receipt-v1",
  product: "quantum-migration-shield",
  cardanoCheck: "indexer-attested",
  not: [
    "a trustless light client",
    "a Midnight transaction",
    "a spend of a frozen contract",
    "mainnet",
  ],
  frozen: {
    mode1: MODE1,
    firewall: FIREWALL,
  },
  sourceChain: {
    name: "cardano-preprod",
    lock: open.lock,
    recover: open.recover,
    keelDigest: open.keelDigest,
    firewall: FIREWALL,
    confirmedOnKoios: true,
  },
  bridgeBinding: {
    midnightBound: bound,
    formula: "keccak256(pad32(firewallHash) || keelDigest)",
  },
  targetChain: {
    name: "midnight-preview",
    contract: MODE1,
    profile: "qvitrn-hybrid-3",
    submitted: false,
    intentWord9: "data",
    intentWord9Data: bound,
    intentHash: intent,
    words: words.map(([name, bytes], index) => ({
      word: index + 1,
      name,
      hex: bytesToHex(bytes),
    })),
  },
};
writeFileSync(outPath, JSON.stringify(receipt, null, 2) + "\n");
console.log(JSON.stringify({
  schema: receipt.schema,
  recover: open.recover,
  midnightBound: bound,
  intentWord9Data: receipt.targetChain.intentWord9Data,
  intentHash: intent,
  submitted: false,
  cardanoCheck: receipt.cardanoCheck,
}, null, 2));
