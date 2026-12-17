import assert from "node:assert/strict";
import * as runtime from "@midnight-ntwrk/compact-runtime";
import { ed25519 } from "@noble/curves/ed25519.js";
import { Contract, pureCircuits, ledger } from "../../midnight/managed-heartbeat/contract/index.js";

function pad(text) {
  const out = new Uint8Array(32);
  out.set(new TextEncoder().encode(text));
  return out;
}
function point(seed) {
  const raw = ed25519.getPublicKey(seed);
  const hex = Buffer.from(raw).toString("hex");
  const p = ed25519.Point.fromHex(hex);
  return { x: p.x, y: p.y };
}
function sign(message, seed) {
  const raw = ed25519.sign(message, seed);
  const R = ed25519.Point.fromHex(Buffer.from(raw.slice(0, 32)).toString("hex"));
  let s = 0n;
  for (let i = 0; i < 32; i += 1) s |= BigInt(raw[32 + i]) << (8n * BigInt(i));
  return { r: { x: R.x, y: R.y }, s };
}
function witness(secret) {
  return (context) => [context.privateState, secret];
}
function storedOf(ctx) {
  const tables = ctx.queryContexts;
  const addr = tables ? Object.keys(tables)[0] : undefined;
  if (!addr) throw new Error("no query context");
  return ledger(tables[addr].state);
}

const attesterSeed = new Uint8Array(32).fill(7);
const strangerSeed = new Uint8Array(32).fill(9);
const vault = pad("keel-vault");
const digest = pad("keel-digest");
const cardanoTx = pad("cardano-tx");

const contract = new Contract({ heartbeatSeed: witness(pad("seed")) });
const init = await contract.initialState(runtime.createConstructorContext({}), vault, point(attesterSeed));
const address = runtime.sampleContractAddress();
const ctx = runtime.createCircuitContext({
  circuitId: "attestKeel",
  contractAddress: address,
  coinPublicKeyOrZswapState: address,
  contractState: init.currentContractState,
  privateState: init.currentPrivateState ?? {},
});

const message = pureCircuits.attestMessage(vault, digest, cardanoTx);
const ok = await contract.circuits.attestKeel(ctx, digest, cardanoTx, sign(message, attesterSeed), point(attesterSeed));
const stored = storedOf(ok.context);
assert.equal(Buffer.from(stored.keelDigest).toString("hex"), Buffer.from(digest).toString("hex"));
assert.equal(Buffer.from(stored.cardanoTx).toString("hex"), Buffer.from(cardanoTx).toString("hex"));
assert.equal(stored.attestations, 1n);

await assert.rejects(
  () => contract.circuits.attestKeel(ctx, digest, cardanoTx, sign(message, strangerSeed), point(strangerSeed)),
  /attester/,
);
await assert.rejects(
  () => contract.circuits.attestKeel(ctx, digest, new Uint8Array(32), sign(pureCircuits.attestMessage(vault, digest, new Uint8Array(32)), attesterSeed), point(attesterSeed)),
  /empty cardano tx/,
);

console.log(JSON.stringify({
  midnightCheck: "pass",
  storedDigest: true,
  storedCardanoTx: true,
  strangerRefused: true,
  emptyTxRefused: true,
}));
