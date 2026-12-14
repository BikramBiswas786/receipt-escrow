#!/usr/bin/env node
/**
 * Deadline classifier. It does not submit a transaction and it does not sign
 * as an auditor. A webhook is used only when KEEL_WATCHTOWER_WEBHOOK is set.
 */
import { blake2b } from "@noble/hashes/blake2b";
import { bytesToHex } from "@noble/hashes/utils";
import { pathToFileURL } from "node:url";

export function assess(nowMs, vaults, leadMs = 86_400_000) {
  if (!Number.isInteger(nowMs)) throw new Error("now");
  if (!Number.isInteger(leadMs) || leadMs < 0) throw new Error("lead");
  return vaults.map((vault) => {
    if (!vault || !Number.isInteger(vault.silentAt)) throw new Error("silentAt");
    const msRemaining = vault.silentAt - nowMs;
    const status = msRemaining <= 0 ? "silent" : msRemaining <= leadMs ? "due" : "alive";
    return { id: vault.id, chain: vault.chain, status, msRemaining };
  });
}

export function continuity(report) {
  const body = JSON.stringify(report);
  return {
    kind: "blake2b-256",
    meaning: "hash of this report, not an auditor signature",
    hash: bytesToHex(blake2b(new TextEncoder().encode(body), { dkLen: 32 })),
  };
}

export function shouldBroadcast(row) {
  return row.status === "silent";
}

/** Keeps a domain-separated descriptor. Does not submit it. */
export function holdPayload(descriptor) {
  if (descriptor == null || descriptor.chain == null) throw new Error("chain");
  return { held: true, submitted: false, chain: descriptor.chain, digest: descriptor.digest };
}

export async function notify(report) {
  const url = process.env.KEEL_WATCHTOWER_WEBHOOK;
  if (!url) return { sent: false, reason: "KEEL_WATCHTOWER_WEBHOOK unset" };
  const res = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(report),
  });
  return { sent: res.ok, status: res.status };
}

function selftest() {
  const now = 1_700_000_000_000;
  const lead = 86_400_000;
  const rows = assess(
    now,
    [
      { id: "due", chain: 0, silentAt: now + 10_000 },
      { id: "alive", chain: 1, silentAt: now + lead + 1 },
      { id: "silent", chain: 0, silentAt: now - 1 },
    ],
    lead,
  );
  if (rows.map((row) => row.status).join(",") !== "due,alive,silent") {
    throw new Error(`bad status ${rows.map((row) => row.status).join(",")}`);
  }
  if (rows.filter(shouldBroadcast).length !== 1) throw new Error("broadcast set");
  const record = continuity(rows);
  if (record.meaning.includes("auditor signature") === false) throw new Error("meaning");
  if (!/^hash of this report/.test(record.meaning)) throw new Error("meaning");
  if (record.hash !== continuity(rows).hash || record.hash.length !== 64) throw new Error("hash");
  const held = holdPayload({ chain: 1, digest: rows[2].id });
  if (held.submitted !== false) throw new Error("submitted");
  console.log(
    JSON.stringify(
      {
        assess: rows.map((row) => row.status),
        broadcast: "silent only, not submitted",
        continuity: record.meaning,
        webhook: "only if KEEL_WATCHTOWER_WEBHOOK is set",
      },
      null,
      2,
    ),
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  selftest();
}
