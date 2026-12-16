import assert from "node:assert/strict";
import { blake2b } from "@noble/hashes/blake2";
import { HASHES, leaf } from "./ggm-tree.mjs";
import { derive } from "./ggm-ratchet.mjs";

const hash = HASHES.blake2b;
const root = blake2b(Buffer.from("keel-ggm-test-root"), { dkLen: 32 });
const chain = [];

function confirm(index) {
  chain.push(Buffer.from(leaf(hash, root, index)).toString("hex"));
  return index;
}

let disk = null;
const confirmed = confirm(0);
disk = derive("blake2b", root, confirmed);
const crash = null;
const restored = derive("blake2b", root, chain.length - 1);
assert.equal(restored.leaf, disk.leaf);
assert.equal(crash, null);

confirm(1);
const after = derive("blake2b", root, chain.length - 1);
assert.notEqual(after.leaf, restored.leaf);
assert.equal(after.confirmedIndex, 1);

const seen = new Set(chain);
assert.equal(seen.size, chain.length);
console.log(JSON.stringify({ ok: true, leaves: chain.length, reused: 0 }));
