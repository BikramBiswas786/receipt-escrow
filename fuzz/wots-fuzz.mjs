import assert from "node:assert/strict";
import { blake2b } from "@noble/hashes/blake2";
import { bytesToHex } from "@noble/hashes/utils";

function hashN(bytes, n) {
  let out = bytes;
  for (let i = 0; i < n; i += 1) out = blake2b(out, { dkLen: 32 });
  return out;
}

const start = blake2b(Buffer.from("wots-fuzz"), { dkLen: 32 });
const full = hashN(start, 15);
let accepted = 0;
for (let digit = 0; digit <= 15; digit += 1) {
  const revealed = hashN(start, digit);
  const walked = hashN(revealed, 15 - digit);
  assert.equal(bytesToHex(walked), bytesToHex(full));
  accepted += 1;
}
const flipped = new Uint8Array(start);
flipped[0] ^= 1;
assert.notEqual(bytesToHex(hashN(flipped, 15)), bytesToHex(full));
console.log(JSON.stringify({ ok: true, digits: accepted, bitFlip: "refused" }));
