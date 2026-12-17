#!/usr/bin/env node
/**
 * Dual-direction check. No spend. No seed.
 *
 * Cardano side: Koios confirms the public recovery, and this script
 * recomputes midnightBound from the public firewall hash and keel digest.
 *
 * Midnight side: the Preview and Preprod indexers are asked whether a
 * known contract stores that bind or digest. A miss is reported as
 * not linked. Compact still cannot verify an Ouroboros header.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";

const FIREWALL = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
const evidence = JSON.parse(readFileSync(new URL("../../evidence/usable-open.json", import.meta.url), "utf8"));

function concat(...parts) {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}
function midnightBound(firewallHash, digestHex) {
  const vault = hexToBytes(firewallHash.padEnd(64, "0").slice(0, 64));
  return bytesToHex(keccak_256(concat(vault, hexToBytes(digestHex))));
}

async function koios(path, body) {
  const res = await fetch(`https://preprod.koios.rest/api/v1/${path}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`koios ${path} ${res.status}`);
  return res.json();
}

async function midnight(url, address) {
  const res = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ query: `{ contract(address: "${address}") { address state } }` }),
  });
  if (!res.ok) throw new Error(`midnight ${res.status}`);
  const data = await res.json();
  const state = data?.data?.contract?.state || "";
  return {
    present: Boolean(data?.data?.contract),
    storesBound: state.includes(evidence.midnightBound),
    storesDigest: state.includes(evidence.keelDigest),
    stateBytes: state.length / 2,
  };
}

const bound = midnightBound(FIREWALL, evidence.keelDigest);
const status = await koios("tx_status", { _tx_hashes: [evidence.recover, evidence.lock] });
const confirmed = Object.fromEntries(status.map((row) => [row.tx_hash, row.num_confirmations > 0]));
const info = await koios("tx_info", { _tx_hashes: [evidence.recover] });
const tx = Array.isArray(info) ? info[0] : null;

const midnightTargets = [
  ["mode1-preview", "https://indexer.preview.shielded.tools/api/v4/graphql", "f125cd8d14d0d13f43e779508ad74a026401c123f09e7493de87a94122a8561c"],
  ["hybrid7-preprod", "https://indexer.preprod.shielded.tools/api/v4/graphql", "4118b4ae33b7092e817143d19490154e5f6f893f31ba1b0fc2c0dcdc0a446d4d"],
];
const midnightChecks = [];
for (const [name, url, address] of midnightTargets) {
  midnightChecks.push({ name, address, ...(await midnight(url, address)) });
}

const report = {
  schema: "dual-check-v1",
  checkedAt: new Date().toISOString(),
  cardanoToMidnight: {
    recoverConfirmed: Boolean(confirmed[evidence.recover]),
    lockConfirmed: Boolean(confirmed[evidence.lock]),
    recoverBlock: tx?.block_height ?? null,
    recomputedBound: bound,
    matchesEvidence: bound === evidence.midnightBound,
    formula: "keccak256(pad32(firewallHash) || keelDigest)",
  },
  midnightToCardano: {
    checked: midnightChecks,
    anyStoresBind: midnightChecks.some((row) => row.storesBound || row.storesDigest),
  },
  linked: false,
  not: [
    "a trustless light client",
    "a Midnight transaction",
    "a spend of the live continuity lock",
    "mainnet",
  ],
  papers: [
    "RFC 8391 XMSS / WOTS+: a one-time hash key is safe only if the secret is not published before the reveal",
    "NIST SP 800-208 and FIPS 205 SLH-DSA: hash-based, stateful or stateless, not an elliptic-curve signature",
    "Cardano CIP-0206 is proposed, not live. Compact still has no lattice verify and no blake2b",
  ],
};
report.linked =
  report.cardanoToMidnight.recoverConfirmed &&
  report.cardanoToMidnight.matchesEvidence &&
  report.midnightToCardano.anyStoresBind;

writeFileSync(new URL("../../evidence/dual-check.json", import.meta.url), JSON.stringify(report, null, 2) + "\n");
console.log(JSON.stringify({
  recoverConfirmed: report.cardanoToMidnight.recoverConfirmed,
  matchesEvidence: report.cardanoToMidnight.matchesEvidence,
  midnightStoresBind: report.midnightToCardano.anyStoresBind,
  linked: report.linked,
}, null, 2));
if (!report.cardanoToMidnight.recoverConfirmed || !report.cardanoToMidnight.matchesEvidence) {
  process.exit(1);
}
