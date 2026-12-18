#!/usr/bin/env node
/**
 * Local signer daemon. The working path is software.
 *
 *   node scripts/signer-daemon.mjs selftest
 *   KEEL_SIGNER_STATE=/tmp/keel-guard.json node scripts/signer-daemon.mjs serve
 *
 * The state file stores the counter and the used leaves. It does not store
 * the seed. openPkcs11() is the hardware boundary and it does not fall back
 * to this process. This is not an HSM, not FIPS 140-3, and not a NIST
 * SP 800-208 certification. On the software path the seed is in this process.
 */
import http from "node:http";
import { chmodSync, existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import { pathToFileURL } from "node:url";
import { openPkcs11, openSoftware } from "./signer.mjs";

export function readGuard(path) {
  if (!existsSync(path)) throw new Error("leaf counter missing");
  let data;
  try {
    data = JSON.parse(readFileSync(path, "utf8"));
  } catch {
    throw new Error("leaf counter broken");
  }
  if (!Number.isInteger(data.counter) || data.counter < 0) throw new Error("counter file is not a count");
  const raw = JSON.stringify(data);
  if (data.master || data.secrets || data.shares || /"y"\s*:/.test(raw)) {
    throw new Error("counter file contains a secret");
  }
  return { kind: "software", counter: data.counter, usedLeaves: data.usedLeaves || [] };
}

export function writeGuard(path, previous, next, usedLeaves) {
  if (!Number.isInteger(previous) || !Number.isInteger(next) || next !== previous + 1) {
    throw new Error("leaf counter is not monotonic");
  }
  const current = readGuard(path);
  if (current.counter !== previous) throw new Error("counter file moved; refusing rollback");
  const body = JSON.stringify({ kind: "software", counter: next, usedLeaves });
  mkdirSync(dirname(path), { recursive: true });
  const tmp = `${path}.tmp`;
  writeFileSync(tmp, body, { mode: 0o600 });
  renameSync(tmp, path);
  chmodSync(path, 0o600);
  return next;
}

export function createSignerService(statePath) {
  const signer = openSoftware(8);
  let guard = readGuard(statePath);
  return {
    signer,
    public() {
      return {
        ...signer.export(),
        persistedCounter: guard.counter,
        persistedLeaves: guard.usedLeaves,
        not: ["FIPS 140-3", "NIST SP 800-208 certification", "an HSM"],
      };
    },
    note(kind, index) {
      const previous = guard.counter;
      signer.note(kind, index);
      const used = signer.export().usedLeaves;
      try {
        writeGuard(statePath, previous, previous + 1, used);
      } catch (error) {
        throw error;
      }
      guard = readGuard(statePath);
      if (guard.counter !== previous + 1) throw new Error("counter rolled back after write");
      return this.public();
    },
    pkcs11() {
      try {
        openPkcs11();
        return { pkcs11: "unexpected", signed: false };
      } catch (error) {
        return { pkcs11: error.code || "refused", signed: false };
      }
    },
  };
}

export function startServer(service, port = 0) {
  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url || "/", "http://127.0.0.1");
    const send = (code, body) => {
      res.writeHead(code, { "content-type": "application/json" });
      res.end(JSON.stringify(body));
    };
    try {
      if (req.method === "GET" && url.pathname === "/health") return send(200, { ok: true, kind: "software" });
      if (req.method === "GET" && url.pathname === "/public") return send(200, service.public());
      if (req.method === "POST" && url.pathname === "/pkcs11") return send(200, service.pkcs11());
      if (req.method === "POST" && url.pathname === "/note") {
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        const body = JSON.parse(Buffer.concat(chunks).toString() || "{}");
        return send(200, service.note(body.kind, body.index));
      }
      send(404, { error: "not found" });
    } catch (error) {
      send(400, { error: error.message, signed: false });
    }
  });
  return new Promise((resolve) => {
    server.listen(port, "127.0.0.1", () => resolve(server));
  });
}

async function selftest() {
  const { mkdtempSync } = await import("node:fs");
  const { tmpdir } = await import("node:os");
  const { join } = await import("node:path");
  const dir = mkdtempSync(join(tmpdir(), "keel-signer-"));
  const statePath = join(dir, "guard.json");
  writeFileSync(statePath, JSON.stringify({ kind: "software", counter: 0, usedLeaves: [] }), { mode: 0o600 });
  const service = createSignerService(statePath);
  const printed = JSON.stringify(service.public());
  if (printed.includes(service.signer.keys.master)) throw new Error("daemon export contained the seed");
  const server = await startServer(service, 0);
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;
  const health = await fetch(`${base}/health`).then((res) => res.json());
  if (health.kind !== "software") throw new Error("health");
  const noted = await fetch(`${base}/note`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ kind: "leaf", index: 0 }),
  }).then((res) => res.json());
  if (noted.persistedCounter !== 1) throw new Error("persist");
  const again = await fetch(`${base}/note`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ kind: "leaf", index: 0 }),
  }).then((res) => res.json());
  if (!/already used/.test(again.error || "")) throw new Error("reuse accepted");
  if (readGuard(statePath).counter !== 1) throw new Error("failed note wrote the counter");
  let rolled = false;
  try {
    writeGuard(statePath, 0, 1, []);
  } catch (error) {
    rolled = /moved|rollback/.test(error.message);
  }
  if (!rolled) throw new Error("rollback write accepted");
  const pk = await fetch(`${base}/pkcs11`, { method: "POST" }).then((res) => res.json());
  if (pk.pkcs11 !== "PKCS11_REQUIRED" || pk.signed !== false) throw new Error("pkcs11");
  server.close();
  console.log(
    JSON.stringify(
      {
        daemon: "127.0.0.1",
        kind: "software",
        export: "public only",
        counter: "persisted, rollback refused",
        pkcs11: pk.pkcs11,
        not: ["HSM", "FIPS 140-3", "NIST SP 800-208 certification"],
      },
      null,
      2,
    ),
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] || "selftest";
  if (cmd === "selftest") {
    selftest();
  } else if (cmd === "serve") {
    const statePath = process.env.KEEL_SIGNER_STATE || "/tmp/keel-signer-guard.json";
    if (!existsSync(statePath)) {
      mkdirSync(dirname(statePath), { recursive: true });
      writeFileSync(statePath, JSON.stringify({ kind: "software", counter: 0, usedLeaves: [] }), { mode: 0o600 });
      chmodSync(statePath, 0o600);
    }
    const port = Number(process.env.KEEL_SIGNER_PORT || 8787);
    const service = createSignerService(statePath);
    startServer(service, port).then((server) => {
      const addr = server.address();
      console.log(JSON.stringify({ kind: "software", listen: `127.0.0.1:${addr.port}`, state: statePath }));
    });
  } else {
    console.log("signer-daemon selftest | serve");
  }
}
