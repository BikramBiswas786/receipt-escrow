#!/usr/bin/env node
/**
 * Same bytes, three hashes. Prints no key.
 * Midnight can run keccak256 and SHA-256. It cannot run blake2b.
 */
import { createHash } from "node:crypto";
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex } from "@noble/hashes/utils";

const msg = new TextEncoder().encode("abc");
const sha = createHash("sha256").update(msg).digest("hex");
const keccak = bytesToHex(keccak_256(msg));
const blake = bytesToHex(blake2b(msg, { dkLen: 32 }));
const expect = {
  sha2: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  keccak: "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45",
  blake2b: "bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319",
};
if (sha !== expect.sha2 || keccak !== expect.keccak || blake !== expect.blake2b) {
  throw new Error("vector mismatch");
}
console.log(
  JSON.stringify(
    {
      message: "abc",
      sha256: sha,
      keccak256: keccak,
      blake2b256: blake,
      cardano: ["blake2b_256", "keccak_256", "sha2_256", "sha3_256"],
      midnight: ["keccak256", "persistentHash (SHA-256)"],
      midnightMissing: ["blake2b"],
      oneHashBothSides: "keccak256",
      hybrid: "blake2b(keccak(m)) still needs blake2b, which Midnight does not have",
    },
    null,
    2,
  ),
);
