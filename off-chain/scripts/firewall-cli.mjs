#!/usr/bin/env node
/**
 * Local ceremony for the treasury firewall.
 *
 *   node scripts/firewall-cli.mjs ceremony
 *   node scripts/firewall-cli.mjs report <state.json>
 *
 * ceremony builds a fresh 2-of-3 split in memory, rebuilds the seed from two
 * shares, and prints only the public view. It does not print the seed or the
 * shares. report prints the same public view from a state file and never the
 * secrets inside it. This is not a SOC2 HSM, YubiHSM, or KMS adapter.
 */
import { readFileSync } from "node:fs";
import { hexToBytes } from "@noble/hashes/utils";
import { createVaultKeys, joinShares, publicView, splitSeed } from "./firewall-lib.mjs";

const [cmd, ...args] = process.argv.slice(2);

if (cmd === "ceremony") {
  const keys = createVaultKeys(8);
  const shares = splitSeed(hexToBytes(keys.master));
  const rebuilt = Buffer.from(joinShares(shares[0], shares[1])).toString("hex");
  if (rebuilt !== keys.master) {
    console.error("share rebuild failed");
    process.exit(1);
  }
  console.log(
    JSON.stringify(
      {
        ceremony: "2-of-3 Shamir over GF(256). Any two shares rebuild the seed.",
        printed: "public view only",
        ...publicView(keys),
        rebuilt: true,
        not: ["SOC2", "YubiHSM", "AWS KMS", "a hosted relayer"],
      },
      null,
      2,
    ),
  );
} else if (cmd === "report") {
  if (!args[0]) {
    console.error("usage: report <state.json>");
    process.exit(1);
  }
  const keys = JSON.parse(readFileSync(args[0], "utf8"));
  console.log(JSON.stringify(publicView(keys), null, 2));
} else {
  console.log("firewall-cli ceremony | report <state.json>");
}
