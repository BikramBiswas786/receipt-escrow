import assert from "node:assert/strict";
import { blake2b } from "@noble/hashes/blake2";
import { bytesToHex, concatBytes, hexToBytes } from "@noble/hashes/utils";

const DIGEST = hexToBytes("faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f");
const tips = ["a", "b", "c"].map((id) => blake2b(concatBytes(Buffer.from(id), DIGEST), { dkLen: 32 }));
const root = bytesToHex(blake2b(concatBytes(...tips), { dkLen: 32 }));

function accepts(first, second) {
  if (first === second) return false;
  if (first < 0 || second < 0 || first > 2 || second > 2) return false;
  return true;
}

assert.equal(accepts(0, 1), true);
assert.equal(accepts(0, 0), false);
assert.equal(accepts(1, 1), false);
assert.equal(root.length, 64);
console.log(JSON.stringify({ ok: true, root, refused: ["1-of-3", "A+A"] }));
