#!/usr/bin/env node
/**
 * Recompute the Keel / Q-VITRN flow hashes from the public descriptor.
 * Prints no seed. Does not submit a transaction.
 */
import { readFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex } from "@noble/hashes/utils";

const flow = JSON.parse(readFileSync(new URL("../../evidence/keel-qvitrn-flow.json", import.meta.url), "utf8"));
const bytes = new TextEncoder().encode(flow.descriptor);
const keel = bytesToHex(blake2b(bytes, { dkLen: 32 }));
const qvitrn = bytesToHex(keccak_256(bytes));
if (keel !== flow.keelCommit) throw new Error("blake2b commit does not match");
if (qvitrn !== flow.qvitrnCommit) throw new Error("keccak commit does not match");
if (keel === qvitrn) throw new Error("the two hashes must differ");
console.log(JSON.stringify({
  ok: true,
  keelCommit: keel,
  qvitrnCommit: qvitrn,
  tx: flow.tx,
  whatItIsNot: flow.whatItIsNot,
}));
