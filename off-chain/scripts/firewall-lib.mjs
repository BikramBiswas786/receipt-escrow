import { blake2b } from "@noble/hashes/blake2b";
import { bytesToHex, hexToBytes, randomBytes } from "@noble/hashes/utils";
import { chmodSync, existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";

export const CHAINS = 67;
export const WIDTH = 16;
export const LEAF_COUNT = 16;
export const MERKLE_DEPTH = 4;
export const CHAIN_CARDANO = 0;
export const CHAIN_EVM = 1;
const WINDOW_MS = 7_776_000_000;

const b2 = (bytes) => blake2b(bytes, { dkLen: 32 });

function concat(...parts) {
  const len = parts.reduce((sum, part) => sum + part.length, 0);
  const out = new Uint8Array(len);
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}

function u8be(value, size) {
  const out = new Uint8Array(size);
  let n = BigInt(value);
  for (let i = size - 1; i >= 0; i--) {
    out[i] = Number(n & 0xffn);
    n >>= 8n;
  }
  return out;
}

export function hashN(bytes, steps) {
  let out = bytes;
  for (let i = 0; i < steps; i++) out = b2(out);
  return out;
}

function nibble(message, index) {
  const byte = message[Math.floor(index / 2)];
  return index % 2 === 0 ? Math.floor(byte / 16) : byte % 16;
}

export function digit(message, index) {
  if (index < 64) return nibble(message, index);
  let checksum = 0;
  for (let i = 0; i < 64; i++) checksum += 15 - nibble(message, i);
  if (index === 64) return Math.floor(checksum / 256);
  if (index === 65) return Math.floor(checksum / 16) % 16;
  return checksum % 16;
}

export function heartbeatChain(count) {
  const seed = randomBytes(32);
  const fromEnd = [seed];
  for (let i = 0; i < count; i++) fromEnd.push(b2(fromEnd[i]));
  const reveals = [];
  for (let k = count - 1; k >= 0; k--) reveals.push(bytesToHex(fromEnd[k]));
  return { tip: bytesToHex(fromEnd[count]), reveals };
}

function leafSecret(master, leaf, chain) {
  return b2(concat(master, Uint8Array.of(leaf), Uint8Array.of(chain)));
}

export function leafKey(master, leaf) {
  const secrets = [];
  const pubkey = [];
  for (let i = 0; i < CHAINS; i++) {
    const secret = leafSecret(master, leaf, i);
    secrets.push(bytesToHex(secret));
    pubkey.push(bytesToHex(hashN(secret, WIDTH - 1)));
  }
  return { secrets, pubkey };
}

export function signDigest(secretsHex, digest) {
  const message = typeof digest === "string" ? hexToBytes(digest) : digest;
  if (message.length !== 32) throw new Error("digest must be 32 bytes");
  return secretsHex.map((hex, index) =>
    bytesToHex(hashN(hexToBytes(hex), digit(message, index))),
  );
}

export function verifyDigest(pubkey, signature, digestHex) {
  const message = hexToBytes(digestHex);
  if (pubkey.length !== CHAINS || signature.length !== CHAINS) return false;
  return pubkey.every((pk, index) => {
    const steps = WIDTH - 1 - digit(message, index);
    return bytesToHex(hashN(hexToBytes(signature[index]), steps)) === pk;
  });
}

export function keyId(pubkey) {
  return bytesToHex(b2(concat(...pubkey.map((hex) => hexToBytes(hex)))));
}

export function merkle(leaves) {
  if (leaves.length !== LEAF_COUNT) throw new Error(`need ${LEAF_COUNT} leaves`);
  let level = leaves.map((hex) => hexToBytes(hex));
  const layers = [level];
  while (level.length > 1) {
    const next = [];
    for (let i = 0; i < level.length; i += 2) next.push(b2(concat(level[i], level[i + 1])));
    level = next;
    layers.push(level);
  }
  const proofs = leaves.map((_, index) => {
    const path = [];
    let cursor = index;
    for (let layer = 0; layer < layers.length - 1; layer++) {
      path.push(bytesToHex(layers[layer][cursor ^ 1]));
      cursor = Math.floor(cursor / 2);
    }
    return path;
  });
  return { root: bytesToHex(layers[layers.length - 1][0]), proofs };
}

function credBytes(scriptHash) {
  return concat(Uint8Array.of(0x01), hexToBytes(scriptHash));
}

export function recoverDigest(scriptHash, lovelace, start, index, chain = CHAIN_CARDANO) {
  return bytesToHex(
    b2(concat(Uint8Array.of(0x00, chain), credBytes(scriptHash), u8be(lovelace, 8), u8be(start, 8), u8be(index, 1))),
  );
}

export function resetDigest(
  scriptHash,
  lovelace,
  start,
  index,
  nextTip,
  nextDeadline,
  heartbeats,
  chain = CHAIN_CARDANO,
) {
  return bytesToHex(
    b2(
      concat(
        Uint8Array.of(0x01, chain),
        credBytes(scriptHash),
        u8be(lovelace, 8),
        u8be(start, 8),
        u8be(index, 1),
        hexToBytes(nextTip),
        u8be(nextDeadline, 8),
        u8be(heartbeats, 1),
      ),
    ),
  );
}

function mul(a, b) {
  let product = 0;
  for (let i = 0; i < 8; i++) {
    if (b & 1) product ^= a;
    const high = a & 0x80;
    a = (a << 1) & 0xff;
    if (high) a ^= 0x1b;
    b >>= 1;
  }
  return product;
}

function inv(a) {
  let result = 1;
  for (let i = 0; i < 254; i++) result = mul(result, a);
  return result;
}

/** 2-of-3 Shamir over GF(256). Any two shares rebuild the seed. */
export function splitSeed(seed) {
  const shares = [1, 2, 3].map((x) => ({ x, y: new Uint8Array(seed.length) }));
  for (let i = 0; i < seed.length; i++) {
    const coeff = randomBytes(1)[0] || 1;
    for (const share of shares) share.y[i] = seed[i] ^ mul(coeff, share.x);
  }
  return shares.map((share) => ({ x: share.x, y: bytesToHex(share.y) }));
}

export function joinShares(first, second) {
  const y1 = hexToBytes(first.y);
  const y2 = hexToBytes(second.y);
  const out = new Uint8Array(y1.length);
  const denom = first.x ^ second.x;
  for (let i = 0; i < y1.length; i++) {
    const left = mul(y1[i], mul(second.x, inv(denom)));
    const right = mul(y2[i], mul(first.x, inv(denom)));
    out[i] = left ^ right;
  }
  return out;
}

export function createVaultKeys(heartbeats = 8) {
  const master = randomBytes(32);
  const beat = heartbeatChain(heartbeats);
  const leaves = Array.from({ length: LEAF_COUNT }, (_, index) => leafKey(master, index));
  const tree = merkle(leaves.map((leaf) => keyId(leaf.pubkey)));
  return {
    master: bytesToHex(master),
    heartbeat: beat,
    nextHeartbeat: 0,
    leaves: leaves.map((leaf, index) => ({ ...leaf, index, used: false })),
    root: tree.root,
    proofs: tree.proofs,
    windowMs: WINDOW_MS,
  };
}

export function publicState(keys) {
  return {
    recoveryRoot: keys.root,
    heartbeatTip: keys.heartbeat.tip,
    heartbeatsRemaining: keys.heartbeat.reveals.length - keys.nextHeartbeat,
    usedLeaves: keys.leaves.filter((leaf) => leaf.used).map((leaf) => leaf.index),
    leafIds: keys.leaves.map((leaf) => keyId(leaf.pubkey)),
    leafCounter: keys.leaves.filter((leaf) => leaf.used).length,
    chain: CHAIN_CARDANO,
  };
}

export function exportPublic(keys) {
  const view = publicState(keys);
  const raw = JSON.stringify(view);
  if (keys.master && raw.includes(keys.master)) throw new Error("export contained the seed");
  for (const leaf of keys.leaves || []) {
    for (const secret of leaf.secrets || []) {
      if (secret && raw.includes(secret)) throw new Error("export contained a chain secret");
    }
  }
  for (const reveal of (keys.heartbeat && keys.heartbeat.reveals) || []) {
    if (reveal && raw.includes(reveal)) throw new Error("export contained a heartbeat reveal");
  }
  for (const share of keys.shares || []) {
    if (share && share.y && raw.includes(share.y)) throw new Error("export contained a share");
  }
  return view;
}

export function publicView(keys, extra = {}) {
  const view = { ...exportPublic(keys), ...extra };
  if (keys.master && JSON.stringify(view).includes(keys.master)) {
    throw new Error("export contained the seed");
  }
  return view;
}

export function noteUsed(keys, kind, index) {
  if (kind === "heartbeat") {
    if (!keys.heartbeat || keys.nextHeartbeat >= keys.heartbeat.reveals.length) {
      throw new Error("heartbeat chain is spent");
    }
    const before = keys.nextHeartbeat;
    keys.nextHeartbeat += 1;
    if (keys.nextHeartbeat !== before + 1) throw new Error("heartbeat counter rolled back");
  } else if (kind === "leaf") {
    if (!Number.isInteger(index) || index < 0 || index >= LEAF_COUNT) {
      throw new Error("leaf out of range");
    }
    const leaf = keys.leaves[index];
    if (!leaf || leaf.used) throw new Error("recovery leaf already used");
    const used = keys.leaves.filter((item) => item.used).length;
    leaf.used = true;
    if (keys.leaves.filter((item) => item.used).length !== used + 1) {
      throw new Error("leaf counter rolled back");
    }
  } else {
    throw new Error("unknown note");
  }
  persistLeaf();
  return keys;
}

function persistLeaf() {
  const path = process.env.KEEL_SIGNER_STATE;
  if (!path) return;
  mkdirSync(dirname(path), { recursive: true });
  let counter = 0;
  let usedLeaves = [];
  if (existsSync(path)) {
    const data = JSON.parse(readFileSync(path, "utf8"));
    if (!Number.isInteger(data.counter) || data.counter < 0) throw new Error("counter file is not a count");
    counter = data.counter;
    usedLeaves = Array.isArray(data.usedLeaves) ? data.usedLeaves : [];
  }
  const next = counter + 1;
  const tmp = `${path}.tmp`;
  writeFileSync(tmp, JSON.stringify({ kind: "software", counter: next, usedLeaves }), { mode: 0o600 });
  renameSync(tmp, path);
  chmodSync(path, 0o600);
}
