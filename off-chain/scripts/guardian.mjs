#!/usr/bin/env node
/**
 * Store-first leaf counter. No HSM, no seed, no chain write.
 * A missing or broken file stops. It does not start again at leaf 0.
 * The file is locked for the write. confirmedIndex is the last leaf
 * already visible on chain; this counter will not go backwards past it.
 */
import { closeSync, existsSync, fsyncSync, openSync, readFileSync, renameSync, unlinkSync, writeSync } from "node:fs";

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

export function readLeaf(path) {
  if (!existsSync(path)) throw new Error("leaf counter missing");
  let parsed;
  try {
    parsed = JSON.parse(readFileSync(path, "utf8"));
  } catch {
    throw new Error("leaf counter broken");
  }
  if (!parsed || !Number.isInteger(parsed.leaf)) throw new Error("leaf counter broken");
  return parsed.leaf;
}

export function initLeaf(path) {
  if (existsSync(path)) throw new Error("leaf counter already exists");
  return commitJson(path, { leaf: -1, writtenAt: new Date().toISOString() });
}

function withLock(path, fn) {
  const lock = `${path}.lock`;
  let fd;
  try {
    fd = openSync(lock, "wx", 0o600);
  } catch {
    throw new Error("leaf counter locked");
  }
  try {
    return fn();
  } finally {
    closeSync(fd);
    unlinkSync(lock);
  }
}

export function advanceLeaf(path, leaf, confirmedIndex) {
  if (!Number.isInteger(leaf) || leaf < 0 || leaf > 15) throw new Error("leaf out of range");
  if (!Number.isInteger(confirmedIndex) || confirmedIndex < -1) throw new Error("confirmed index");
  return withLock(path, () => {
    const previous = readLeaf(path);
    if (confirmedIndex > previous) throw new Error("chain ahead of counter");
    if (leaf <= confirmedIndex) throw new Error("leaf already on chain");
    if (leaf <= previous) throw new Error(`leaf reuse refused: ${leaf} after ${previous}`);
    if (leaf !== previous + 1) throw new Error("leaf must be the next index");
    return commitJson(path, { leaf, confirmedIndex, writtenAt: new Date().toISOString() });
  });
}

if (process.argv[1] && process.argv[1].endsWith("guardian.mjs") && process.argv[2] === "selftest") {
  const path = "/tmp/keel-leaf-selftest.json";
  try { unlinkSync(path); } catch { /* fresh */ }
  try { unlinkSync(`${path}.lock`); } catch { /* fresh */ }
  let missing = false;
  try {
    advanceLeaf(path, 0, -1);
  } catch (error) {
    missing = String(error.message).includes("leaf counter missing");
  }
  if (!missing) throw new Error("missing file was not refused");
  initLeaf(path);
  const first = advanceLeaf(path, 0, -1);
  if (first.leaf !== 0) throw new Error("first leaf");
  let refused = false;
  try {
    advanceLeaf(path, 0, -1);
  } catch (error) {
    refused = String(error.message).includes("leaf reuse");
  }
  if (!refused) throw new Error("reuse was not refused");
  const second = advanceLeaf(path, 1, 0);
  if (second.leaf !== 1) throw new Error("second leaf");
  let ahead = false;
  try {
    advanceLeaf(path, 2, 5);
  } catch (error) {
    ahead = String(error.message).includes("chain ahead");
  }
  if (!ahead) throw new Error("a chain ahead of the file was accepted");
  console.log(JSON.stringify({ ok: true, leaf: second.leaf, reused: "refused", missing: "refused", hsm: false }));
}
