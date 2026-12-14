#!/usr/bin/env node
/**
 * Deadline classifier and payload holder.
 *
 *   node scripts/watchtower.mjs selftest
 *   node scripts/watchtower.mjs once vaults.example.json
 *
 * It does not submit a transaction. relay() throws unless
 * KEEL_RELAYER_SUBMIT=1 and the caller passes a submit function.
 * continuity() is a blake2b of the report, not an auditor signature.
 * notify() posts only when KEEL_WATCHTOWER_WEBHOOK is set. That URL can be
 * a Slack or PagerDuty webhook the operator created. This file does not
 * contain a token.
 */
import http from "node:http";
import { readFileSync, writeFileSync } from "node:fs";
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
    return {
      id: vault.id,
      chain: vault.chain,
      status,
      msRemaining,
      address: vault.address,
    };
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

export function writeContinuity(report, path) {
  const record = { report, continuity: continuity(report) };
  writeFileSync(path, JSON.stringify(record, null, 2));
  return record.continuity;
}

export function shouldBroadcast(row) {
  return row.status === "silent";
}

/** Keeps a domain-separated descriptor. Does not submit it. */
export function holdPayload(descriptor) {
  if (descriptor == null || descriptor.chain == null) throw new Error("chain");
  return { held: true, submitted: false, chain: descriptor.chain, digest: descriptor.digest };
}

export function relay(row, submit) {
  if (process.env.KEEL_RELAYER_SUBMIT !== "1") {
    throw Object.assign(new Error("KEEL_RELAYER_SUBMIT is not 1. Nothing was broadcast."), {
      code: "RELAY_DISABLED",
    });
  }
  if (typeof submit !== "function") {
    throw Object.assign(new Error("no submit hook. Nothing was broadcast."), { code: "RELAY_UNBOUND" });
  }
  if (!shouldBroadcast(row)) {
    throw Object.assign(new Error("vault is not silent. Nothing was broadcast."), { code: "NOT_SILENT" });
  }
  const result = submit(holdPayload({ chain: row.chain, digest: row.id }));
  return { handedToHook: true, submittedByThisProcess: false, id: row.id, chain: row.chain, result };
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

function listen(port = 0) {
  return new Promise((resolve) => {
    const hits = [];
    const server = http.createServer(async (req, res) => {
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      hits.push(JSON.parse(Buffer.concat(chunks).toString() || "{}"));
      res.writeHead(204);
      res.end();
    });
    server.listen(port, "127.0.0.1", () => resolve({ server, hits, port: server.address().port }));
  });
}

async function selftest() {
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
  if (!/^hash of this report/.test(record.meaning)) throw new Error("meaning");
  if (record.hash !== continuity(rows).hash || record.hash.length !== 64) throw new Error("hash");
  const held = holdPayload({ chain: 1, digest: "abc" });
  if (held.submitted !== false) throw new Error("submitted");

  const previousRelay = process.env.KEEL_RELAYER_SUBMIT;
  delete process.env.KEEL_RELAYER_SUBMIT;
  let refused = false;
  try {
    relay(rows[2], () => true);
  } catch (error) {
    refused = error.code === "RELAY_DISABLED";
  }
  if (!refused) throw new Error("relay broadcast without the flag");
  process.env.KEEL_RELAYER_SUBMIT = "1";
  let unbound = false;
  try {
    relay(rows[2]);
  } catch (error) {
    unbound = error.code === "RELAY_UNBOUND";
  }
  if (!unbound) throw new Error("relay accepted a missing hook");
  const sent = relay(rows[2], (payload) => payload);
  if (sent.handedToHook !== true || sent.submittedByThisProcess !== false) throw new Error("hook");
  if (sent.result.submitted !== false) throw new Error("hook submitted");
  if (previousRelay === undefined) delete process.env.KEEL_RELAYER_SUBMIT;
  else process.env.KEEL_RELAYER_SUBMIT = previousRelay;

  const hook = await listen();
  const previousHook = process.env.KEEL_WATCHTOWER_WEBHOOK;
  process.env.KEEL_WATCHTOWER_WEBHOOK = `http://127.0.0.1:${hook.port}/hook`;
  const posted = await notify({ rows, continuity: record });
  if (!posted.sent || hook.hits.length !== 1) throw new Error("webhook");
  if (hook.hits[0].continuity.meaning.includes("auditor") === false) throw new Error("webhook meaning");
  hook.server.close();
  if (previousHook === undefined) delete process.env.KEEL_WATCHTOWER_WEBHOOK;
  else process.env.KEEL_WATCHTOWER_WEBHOOK = previousHook;

  console.log(
    JSON.stringify(
      {
        assess: rows.map((row) => row.status),
        broadcast: "refused unless KEEL_RELAYER_SUBMIT=1 and a submit hook is passed",
        continuity: record.meaning,
        webhook: "posted to a local URL in the selftest; unset means not sent",
      },
      null,
      2,
    ),
  );
}

function once(path) {
  const file = JSON.parse(readFileSync(path, "utf8"));
  const now = Date.now();
  const rows = assess(now, file.vaults);
  const report = { now, rows, continuity: continuity(rows) };
  console.log(JSON.stringify(report, null, 2));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] || "selftest";
  if (cmd === "selftest") selftest();
  else if (cmd === "once") once(process.argv[3] || new URL("./vaults.example.json", import.meta.url));
  else console.log("watchtower selftest | once [vaults.json]");
}
