// Launch gate. A hardware class refuses a SoftHSM token before any signature.
import { execFileSync } from "node:child_process";
import { pathToFileURL } from "node:url";

export function tokenReport({ module, tool = "pkcs11-tool" }) {
  if (!module) {
    throw Object.assign(new Error("KEEL_PKCS11_MODULE is unset."), { code: "PKCS11_REQUIRED" });
  }
  try {
    return execFileSync(tool, ["--module", module, "--list-token-slots"], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  } catch (error) {
    const detail = `${error.stderr || error.message || ""}`.slice(0, 180);
    throw Object.assign(new Error(`PKCS#11 token could not be read. ${detail}`), { code: "PKCS11_TOKEN" });
  }
}

export function assertHardwareClass(report) {
  const text = String(report || "");
  if (/softhsm/i.test(text)) {
    throw Object.assign(
      new Error("launch refuses a SoftHSM token. Point KEEL_PKCS11_MODULE at a hardware module."),
      { code: "SOFTWARE_TOKEN" },
    );
  }
  if (!/token manufacturer\s*:/i.test(text)) {
    throw Object.assign(new Error("PKCS#11 did not report a token manufacturer."), { code: "PKCS11_TOKEN" });
  }
  return true;
}

function main() {
  const modulePath = process.env.KEEL_PKCS11_MODULE;
  const tool = process.env.KEEL_PKCS11_TOOL || "pkcs11-tool";
  try {
    assertHardwareClass(tokenReport({ module: modulePath, tool }));
    process.stdout.write(`${JSON.stringify({ launchClass: "hardware", refused: false })}\n`);
  } catch (error) {
    process.stdout.write(`${JSON.stringify({ launchClass: "refused", code: error.code, reason: error.message })}\n`);
    process.exit(error.code === "SOFTWARE_TOKEN" ? 2 : 1);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main();
}
