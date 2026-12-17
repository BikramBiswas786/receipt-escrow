#!/usr/bin/env node
/**
 * Public Cardano recovery, checked from the Midnight side.
 * Creates a Preview fee wallet outside the repo if one is missing.
 * Prints only the public address and the tNIGHT balance.
 * Sends nothing when the balance is zero. Never prints a seed.
 */
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const qvitrn = process.env.QVITRN_ROOT || join(here, "..", "..", "..", "qvitrn-mode1");
if (!existsSync(join(qvitrn, "scripts", "tester", "wallet-file.mjs"))) {
  throw new Error(`QVITRN_ROOT does not point at qvitrn-mode1 (${qvitrn})`);
}
const { createFunderFile, loadFunderSeed } = await import(pathToFileURL(join(qvitrn, "scripts", "tester", "wallet-file.mjs")).href);
const { PREVIEW } = await import(pathToFileURL(join(qvitrn, "scripts", "tester", "preview.mjs")).href);
const { openWallet, balances } = await import(pathToFileURL(join(qvitrn, "scripts", "tester", "midnight.mjs")).href);
const sdk = await import(pathToFileURL(join(qvitrn, "node_modules", "@midnightntwrk", "wallet-sdk", "dist", "index.js")).href);

const created = createFunderFile();
const { seed } = loadFunderSeed();
const seeds = sdk.WalletSeeds.fromMasterSeed(Buffer.from(seed, "hex"));
const keystore = sdk.createKeystore({ kind: "schnorr", secret: seeds.unshielded }, "preview");
console.log(JSON.stringify({
  walletFile: created.path,
  walletCreated: created.created,
  address: keystore.getBech32Address().toString(),
  stage: "address",
}));

const handle = await openWallet(seed, PREVIEW, "keel fee wallet");
const bal = await balances(handle);
console.log(JSON.stringify({
  address: bal.unshieldedAddress,
  night: bal.night.toString(),
  funded: bal.night > 0n,
  sent: false,
  stage: "balance",
}));
await handle.wallet.stop?.();
if (bal.night === 0n) process.exit(2);
