#!/usr/bin/env node
/**
 * Software ceremony for the treasury firewall.
 *
 *   node scripts/firewall-cli.mjs ceremony
 *   node scripts/firewall-cli.mjs report <state.json>
 *   node scripts/firewall-cli.mjs pkcs11
 *
 * ceremony builds a fresh 2-of-3 split in this process, rebuilds the seed from
 * two shares, and prints only the public view. The signer is labeled software.
 * pkcs11 refuses unless KEEL_PKCS11_MODULE loads, and it does not sign.
 * This is not FIPS 140-3, NIST SP 800-208 certification, SOC2, YubiHSM, or KMS.
 */
import { readFileSync } from "node:fs";
import { hexToBytes } from "@noble/hashes/utils";
import { exportPublic, joinShares, splitSeed } from "./firewall-lib.mjs";
import { openPkcs11, openSoftware } from "./signer.mjs";

const [cmd, ...args] = process.argv.slice(2);

if (cmd === "ceremony") {
  const signer = openSoftware(8);
  const shares = splitSeed(hexToBytes(signer.keys.master));
  const rebuilt = Buffer.from(joinShares(shares[0], shares[1])).toString("hex");
  if (rebuilt !== signer.keys.master) {
    console.error("share rebuild failed");
    process.exit(1);
  }
  const printed = signer.export();
  console.log(
    JSON.stringify(
      {
        ceremony: "software 2-of-3 Shamir over GF(256). Any two shares rebuild the seed in this process.",
        printed: "public view only",
        ...printed,
        rebuilt: true,
        not: ["FIPS 140-3", "NIST SP 800-208 certification", "SOC2", "YubiHSM", "AWS KMS", "a hosted relayer"],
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
  console.log(JSON.stringify(exportPublic(keys), null, 2));
} else if (cmd === "pkcs11") {
  try {
    openPkcs11();
    console.error("pkcs11 returned without a signature boundary");
    process.exit(1);
  } catch (error) {
    console.log(JSON.stringify({ pkcs11: error.code || "refused", signed: false }, null, 2));
    process.exit(error.code === "PKCS11_REQUIRED" || error.code === "PKCS11_MISSING" || error.code === "PKCS11_UNBOUND" ? 0 : 1);
  }
} else {
  console.log("firewall-cli ceremony | report <state.json> | pkcs11");
  console.log("daemon: node scripts/signer-daemon.mjs selftest");
}
