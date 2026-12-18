#!/usr/bin/env node
/**
 * PKCS#11 adapter. Signs by calling pkcs11-tool, which calls C_Sign on
 * KEEL_PKCS11_MODULE. SoftHSM is a software token. This is not a YubiHSM,
 * not CloudHSM, not FIPS 140-3, and not NIST SP 800-208 certification.
 * There is no software-signature fallback under this name.
 */
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

export function signWithModule({ module, pin, id = "01", message, tool = "pkcs11-tool", mechanism = "ECDSA" }) {
  if (!module) {
    throw Object.assign(new Error("KEEL_PKCS11_MODULE is unset. Refusing a software fallback."), {
      code: "PKCS11_REQUIRED",
    });
  }
  if (!pin) {
    throw Object.assign(new Error("KEEL_PKCS11_PIN is unset. No signature was produced."), {
      code: "PKCS11_PIN",
    });
  }
  const dir = mkdtempSync(join(tmpdir(), "keel-pkcs11-"));
  const input = join(dir, "msg");
  const output = join(dir, "sig");
  writeFileSync(input, message);
  try {
    execFileSync(
      tool,
      [
        "--module",
        module,
        "--login",
        "--pin",
        pin,
        "--sign",
        "--id",
        id,
        "--mechanism",
        mechanism,
        "--input-file",
        input,
        "--output-file",
        output,
      ],
      { stdio: ["ignore", "pipe", "pipe"] },
    );
  } catch (error) {
    throw Object.assign(
      new Error(`PKCS#11 C_Sign failed (${error.status ?? error.code ?? "exec"}). No software signature was produced.`),
      { code: "PKCS11_SIGN" },
    );
  }
  const signature = readFileSync(output);
  if (!signature.length) {
    throw Object.assign(new Error("PKCS#11 returned an empty signature."), { code: "PKCS11_SIGN" });
  }
  return signature;
}

function selftest() {
  const previous = process.env.KEEL_PKCS11_MODULE;
  delete process.env.KEEL_PKCS11_MODULE;
  let refused = false;
  try {
    signWithModule({ module: process.env.KEEL_PKCS11_MODULE, pin: "1234", message: Buffer.from("x") });
  } catch (error) {
    refused = error.code === "PKCS11_REQUIRED";
  }
  if (previous === undefined) delete process.env.KEEL_PKCS11_MODULE;
  else process.env.KEEL_PKCS11_MODULE = previous;
  if (!refused) throw new Error("signed without a module");

  const module = process.env.KEEL_PKCS11_MODULE;
  const pin = process.env.KEEL_PKCS11_PIN;
  const tool = process.env.KEEL_PKCS11_TOOL || "pkcs11-tool";
  if (!module || !pin) {
    console.log(JSON.stringify({ pkcs11: "PKCS11_REQUIRED path ok", sign: "skipped, module unset" }, null, 2));
    return;
  }
  const signature = signWithModule({
    module,
    pin,
    id: process.env.KEEL_PKCS11_ID || "01",
    message: Buffer.from("keel-pkcs11"),
    tool,
  });
  console.log(
    JSON.stringify(
      {
        pkcs11: "C_Sign",
        module: "present",
        signatureBytes: signature.length,
        token: "SoftHSM is a software token",
        not: ["YubiHSM", "CloudHSM", "FIPS 140-3", "NIST SP 800-208 certification"],
      },
      null,
      2,
    ),
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  selftest();
}
