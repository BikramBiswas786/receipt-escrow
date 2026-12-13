#!/usr/bin/env node
/**
 * Keel CLI. Hash-based one-time keys for the WOTS vault.
 *
 *   node scripts/keel.mjs keygen
 *   node scripts/keel.mjs sign <message-byte> <sk0> <sk1> <sk2> <sk3>
 *   node scripts/keel.mjs verify <message-byte> <pk...> <sig...>
 *
 * Secrets print once. Do not commit them. Do not reuse a signature.
 */
import { createHash } from "node:crypto";
import { randomBytes } from "node:crypto";

const W = 16;

function keccak(bytes) {
  return createHash("sha3-256").update(bytes).digest();
}

function hashN(bytes, n) {
  let out = bytes;
  for (let i = 0; i < n; i++) out = keccak(out);
  return out;
}

function expectedDigit(message, index) {
  const d0 = Math.floor(message / 16);
  const d1 = message % 16;
  const c = (W - 1 - d0) + (W - 1 - d1);
  if (index === 0) return d0;
  if (index === 1) return d1;
  if (index === 2) return Math.floor(c / 16);
  return c % 16;
}

function hexToBytes(hex) {
  return Buffer.from(hex, "hex");
}

const [cmd, ...args] = process.argv.slice(2);

if (cmd === "keygen") {
  const secrets = [0, 1, 2, 3].map(() => randomBytes(32));
  const publicKey = secrets.map((sk) => hashN(sk, W - 1).toString("hex"));
  console.log(JSON.stringify({
    publicKey,
    secrets: secrets.map((sk) => sk.toString("hex")),
    note: "Store secrets in a KMS. This key signs once.",
  }, null, 2));
} else if (cmd === "sign") {
  const message = Number(args[0]);
  const secrets = args.slice(1);
  if (!Number.isInteger(message) || message < 0 || message > 255 || secrets.length !== 4) {
    console.error("usage: sign <0-255> <sk0> <sk1> <sk2> <sk3>");
    process.exit(1);
  }
  const signature = secrets.map((hex, i) => hashN(hexToBytes(hex), expectedDigit(message, i)).toString("hex"));
  console.log(JSON.stringify({ message, signature, warning: "one-time; do not reuse" }));
} else if (cmd === "verify") {
  const message = Number(args[0]);
  const publicKey = args.slice(1, 5);
  const signature = args.slice(5, 9);
  if (publicKey.length !== 4 || signature.length !== 4) {
    console.error("usage: verify <0-255> <pk0..pk3> <sig0..sig3>");
    process.exit(1);
  }
  const ok = publicKey.every((pk, i) => {
    const steps = W - 1 - expectedDigit(message, i);
    return hashN(hexToBytes(signature[i]), steps).toString("hex") === pk;
  });
  console.log(ok ? "ok" : "refused");
  process.exit(ok ? 0 : 1);
} else {
  console.log("keel keygen | sign <byte> <sk...> | verify <byte> <pk...> <sig...>");
}
