#!/usr/bin/env node
/**
 * Software ceremony, plus a PKCS#11 boundary that refuses to sign.
 *
 * The software object is labeled "software". Its export is the public view.
 * openPkcs11() throws when KEEL_PKCS11_MODULE is unset, missing, or unloadable.
 * It does not fall back to the software signer. This is not FIPS 140-3, not a
 * certified NIST SP 800-208 module, and it does not claim the seed never
 * touches RAM. The software path holds the seed in this process.
 */
import { createRequire } from "node:module";
import { existsSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { createVaultKeys, exportPublic, noteUsed } from "./firewall-lib.mjs";
import { signWithModule } from "./pkcs11-adapter.mjs";
import { assertHardwareClass, tokenReport } from "./hsm-class.mjs";

export function bump(counter) {
  if (!Number.isInteger(counter) || counter < 0) throw new Error("counter is not a count");
  const next = counter + 1;
  if (next <= counter) throw new Error("counter rolled back");
  return next;
}

export function commitCounter(state, next) {
  if (!state || !Number.isInteger(state.counter) || state.counter < 0) {
    throw new Error("missing counter");
  }
  if (next !== state.counter + 1) throw new Error("leaf counter is not monotonic");
  state.counter = next;
  return state.counter;
}

export function openSoftware(heartbeats = 8) {
  const signer = {
    kind: "software",
    keys: createVaultKeys(heartbeats),
    counter: 0,
    note(kind, index) {
      noteUsed(this.keys, kind, index);
      commitCounter(this, bump(this.counter));
    },
    export() {
      return { kind: this.kind, counter: this.counter, ...exportPublic(this.keys) };
    },
  };
  return signer;
}

export function openForMode(heartbeats = 8) {
  if (process.env.KEEL_SIGNER_MODE === "production") {
    if (!process.env.KEEL_PKCS11_MODULE) {
      throw Object.assign(
        new Error("production mode refuses the software signer. Set KEEL_PKCS11_MODULE or leave the mode unset for tests."),
        { code: "SOFTWARE_REFUSED" },
      );
    }
    if (!process.env.KEEL_PKCS11_PIN) {
      throw Object.assign(new Error("KEEL_PKCS11_PIN is unset. No signature was produced."), { code: "PKCS11_PIN" });
    }
    if (process.env.KEEL_HSM_CLASS === "hardware") {
      assertHardwareClass(tokenReport({
        module: process.env.KEEL_PKCS11_MODULE,
        tool: process.env.KEEL_PKCS11_TOOL || "pkcs11-tool",
      }));
    }
    return {
      kind: "pkcs11",
      sign(message) {
        return signWithModule({
          module: process.env.KEEL_PKCS11_MODULE,
          pin: process.env.KEEL_PKCS11_PIN,
          id: process.env.KEEL_PKCS11_ID || "01",
          message: Buffer.from(message),
          tool: process.env.KEEL_PKCS11_TOOL || "pkcs11-tool",
          mechanism: process.env.KEEL_PKCS11_MECHANISM || "ECDSA",
        });
      },
    };
  }
  return openSoftware(heartbeats);
}

export function openPkcs11() {
  const modulePath = process.env.KEEL_PKCS11_MODULE;
  if (!modulePath) {
    throw Object.assign(
      new Error("KEEL_PKCS11_MODULE is unset. Refusing a software fallback."),
      { code: "PKCS11_REQUIRED" },
    );
  }
  if (!existsSync(modulePath)) {
    throw Object.assign(new Error("KEEL_PKCS11_MODULE does not exist."), { code: "PKCS11_MISSING" });
  }
  try {
    createRequire(import.meta.url)(modulePath);
  } catch (error) {
    throw Object.assign(
      new Error(
        `PKCS#11 module did not load (${error.code || error.message}). No software signature was produced.`,
      ),
      { code: "PKCS11_UNBOUND" },
    );
  }
  throw Object.assign(
    new Error("PKCS#11 module loaded but this process has no C_Sign binding. No signature was produced."),
    { code: "PKCS11_UNBOUND" },
  );
}

function selftest() {
  const signer = openSoftware(4);
  const printed = signer.export();
  const raw = JSON.stringify(printed);
  if (printed.kind !== "software") throw new Error("software signer was not labeled");
  if (raw.includes(signer.keys.master)) throw new Error("export contained the seed");
  for (const leaf of signer.keys.leaves) {
    for (const secret of leaf.secrets) {
      if (raw.includes(secret)) throw new Error("export contained a chain secret");
    }
  }
  for (const reveal of signer.keys.heartbeat.reveals) {
    if (raw.includes(reveal)) throw new Error("export contained a heartbeat reveal");
  }
  signer.note("leaf", 0);
  if (signer.counter !== 1) throw new Error("counter did not advance");
  let reused = false;
  try {
    signer.note("leaf", 0);
  } catch (error) {
    reused = /already used/.test(error.message);
  }
  if (!reused) throw new Error("leaf reuse was accepted");
  if (signer.counter !== 1) throw new Error("failed note advanced the counter");

  const state = { counter: 2 };
  commitCounter(state, 3);
  let rolled = false;
  try {
    commitCounter(state, 3);
  } catch (error) {
    rolled = /not monotonic/.test(error.message);
  }
  if (!rolled) throw new Error("a repeated counter was accepted");
  try {
    commitCounter(state, 2);
    throw new Error("a decreased counter was accepted");
  } catch (error) {
    if (!/not monotonic/.test(error.message)) throw error;
  }

  const previous = process.env.KEEL_PKCS11_MODULE;
  delete process.env.KEEL_PKCS11_MODULE;
  let refused = false;
  try {
    openPkcs11();
  } catch (error) {
    refused = error.code === "PKCS11_REQUIRED";
  }
  if (previous === undefined) delete process.env.KEEL_PKCS11_MODULE;
  else process.env.KEEL_PKCS11_MODULE = previous;
  if (!refused) throw new Error("pkcs11 signed without a module");

  process.env.KEEL_SIGNER_MODE = "production";
  delete process.env.KEEL_PKCS11_MODULE;
  let productionRefused = false;
  try {
    openForMode(4);
  } catch (error) {
    productionRefused = error.code === "SOFTWARE_REFUSED";
  }
  delete process.env.KEEL_SIGNER_MODE;
  if (!productionRefused) throw new Error("production mode accepted the software signer");

  console.log(
    JSON.stringify(
      {
        software: "labeled",
        export: "public only",
        counter: "monotonic",
        reuse: "refused",
        pkcs11: "PKCS11_REQUIRED",
        not: ["FIPS 140-3", "NIST SP 800-208 certification", "seed never touches RAM"],
      },
      null,
      2,
    ),
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  selftest();
}
