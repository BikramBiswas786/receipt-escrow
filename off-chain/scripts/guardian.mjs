#!/usr/bin/env node
/**
 * Store-first leaf counter. No HSM, no seed, no chain write.
 * Writes the next leaf, fsyncs, reads it back, then refuses a lower or equal leaf.
 */
import { closeSync, fsyncSync, openSync, readFileSync, renameSync, writeSync } from "node:fs";

export function commitJson(path, value) {
  const body = JSON.stringify(value);
  const tmp = `${path}.tmp`;
  const fd = openSync(tmp, "w", 0o600);
  writeSync(fd, body);
  fsyncSync(fd);
  closeSync(fd);
  if (readFileSync(tmp, "utf8") !== body) throw new Error("read-back failed");
  renameSync(tmp, path);
  if (readFileSync(path, "utf8") !== body) throw new Error("final read-back failed");
  return JSON.parse(body);
}

export function advanceLeaf(path, leaf) {
  if (!Number.isInteger(leaf) || leaf < 0 || leaf > 15) throw new Error("leaf out of range");
  let previous = -1;
  try {
    previous = JSON.parse(readFileSync(path, "utf8")).leaf;
  } catch {
    previous = -1;
  }
  if (leaf <= previous) throw new Error(`leaf reuse refused: ${leaf} after ${previous}`);
  return commitJson(path, { leaf, writtenAt: new Date().toISOString() });
}

if (process.argv[1] && process.argv[1].endsWith("guardian.mjs") && process.argv[2] === "selftest") {
  const path = "/tmp/keel-leaf-selftest.json";
  const first = advanceLeaf(path, 0);
  if (first.leaf !== 0) throw new Error("first leaf");
  let refused = false;
  try {
    advanceLeaf(path, 0);
  } catch (error) {
    refused = String(error.message).includes("leaf reuse");
  }
  if (!refused) throw new Error("reuse was not refused");
  const second = advanceLeaf(path, 1);
  if (second.leaf !== 1) throw new Error("second leaf");
  console.log(JSON.stringify({ ok: true, leaf: second.leaf, reused: "refused", hsm: false }));
}
