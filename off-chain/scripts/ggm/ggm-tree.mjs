import { blake2b } from "@noble/hashes/blake2";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, concatBytes } from "@noble/hashes/utils";

export const HASHES = {
  blake2b: (bytes) => blake2b(bytes, { dkLen: 32 }),
  keccak: keccak_256,
};

export function prf(hash, key, label) {
  return hash(concatBytes(key, label));
}

export function leaf(hash, root, index, depth = 4) {
  if (!Number.isInteger(index) || index < 0 || index >= 2 ** depth) throw new Error("index out of range");
  let node = root;
  for (let bit = depth - 1; bit >= 0; bit -= 1) {
    node = prf(hash, node, Uint8Array.of((index >> bit) & 1));
  }
  return node;
}

export function hexLeaf(hash, rootHex, index) {
  return bytesToHex(leaf(hash, Uint8Array.from(Buffer.from(rootHex, "hex")), index));
}
