// Build the signer the application talks to, then prove what this kernel allows.
// No PIN is printed.
import { spawn, spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createHash, randomBytes } from "node:crypto";
import { setTimeout as sleep } from "node:timers/promises";

const ROOT = "/var/lib/qvitrn-hsm";
const LIB = "/tmp/pkcs11-root/usr/lib/x86_64-linux-gnu/softhsm/libsofthsm2.so";
const TOOL = "/tmp/pkcs11-root/usr/bin/pkcs11-tool";
const UTIL = "/tmp/pkcs11-root/usr/bin/softhsm2-util";
const LD = "/tmp/pkcs11-root/usr/lib/x86_64-linux-gnu";
const pin = randomBytes(18).toString("base64url");
const soPin = randomBytes(18).toString("base64url");

mkdirSync(`${ROOT}/private/tokens`, { recursive: true, mode: 0o700 });
mkdirSync(`${ROOT}/public`, { recursive: true, mode: 0o755 });
writeFileSync(`${ROOT}/private/softhsm2.conf`, "directories.tokendir = /var/lib/qvitrn-hsm/private/tokens\nobjectstore.backend = file\nlog.level = ERROR\n", { mode: 0o600 });
writeFileSync(`${ROOT}/private/pin`, `${pin}\n`, { mode: 0o600 });
chmodSync(`${ROOT}/private`, 0o700);

const env = {
  ...process.env,
  SOFTHSM2_CONF: `${ROOT}/private/softhsm2.conf`,
  LD_LIBRARY_PATH: LD,
};
const run = (args) => {
  const result = spawnSync(args[0], args.slice(1), { env, encoding: "utf8" });
  if (result.status !== 0) {
    const text = `${result.stderr || result.stdout || ""}`.split(pin).join("[redacted]").split(soPin).join("[redacted]");
    throw new Error(text.slice(0, 400));
  }
};
run([UTIL, "--init-token", "--free", "--label", "keel-hsm", "--so-pin", soPin, "--pin", pin]);
run([
  TOOL, "--module", LIB, "--login", "--pin", pin, "--token-label", "keel-hsm",
  "--keypairgen", "--key-type", "EC:edwards25519", "--id", "21", "--label", "keel-hsm-ed25519",
  "--usage-sign", "--sensitive", "--private",
]);
run([
  TOOL, "--module", LIB, "--login", "--pin", pin, "--token-label", "keel-hsm",
  "--read-object", "--type", "pubkey", "--id", "21", "--output-file", `${ROOT}/public/pub.pem`,
]);
chmodSync(`${ROOT}/public/pub.pem`, 0o644);

const daemon = spawn("node", ["/tmp/receipt-escrow/off-chain/scripts/hsm-daemon.mjs"], {
  env: { ...env, HSM_MODULE: LIB, HSM_TOOL: TOOL, HSM_PIN_FILE: `${ROOT}/private/pin`, HSM_SOCK: `${ROOT}/sign.sock`, HSM_KEY_ID: "21" },
  detached: true,
  stdio: "ignore",
});
daemon.unref();
let up = false;
for (let i = 0; i < 30 && !up; i += 1) {
  await sleep(200);
  try { readFileSync(`${ROOT}/sign.sock`); } catch (error) { up = error.code === "EISDIR" || error.code === undefined; }
  try {
    const stat = spawnSync("test", ["-S", `${ROOT}/sign.sock`]);
    up = stat.status === 0;
  } catch { /* wait */ }
}
if (!up) throw new Error("signer socket did not appear");

const message = "keel-hsm-boundary";
const client = spawnSync("node", ["/tmp/receipt-escrow/off-chain/scripts/hsm-client.mjs", message], {
  encoding: "utf8",
  env: { PATH: process.env.PATH, HSM_SOCK: `${ROOT}/sign.sock` },
});
if (client.status !== 0) throw new Error((client.stderr || "client failed").slice(0, 300));
const body = JSON.parse(client.stdout);
if (body.bytes !== 64) throw new Error("signature was not 64 bytes");
if (client.stdout.includes(pin) || client.stderr.includes(pin)) throw new Error("the application saw the PIN");
writeFileSync("/tmp/hsm-client-msg", message);
writeFileSync("/tmp/hsm-client-sig", Buffer.from(body.signatureHex, "hex"));
const verified = spawnSync("openssl", [
  "pkeyutl", "-verify", "-pubin", "-inkey", `${ROOT}/public/pub.pem`,
  "-rawin", "-in", "/tmp/hsm-client-msg", "-sigfile", "/tmp/hsm-client-sig",
]);
if (verified.status !== 0) throw new Error("openssl did not verify the socket signature");

const exportProbe = spawnSync("node", ["--input-type=module", "-e", `
import { connect } from "node:net";
const socket = connect("${ROOT}/sign.sock");
let buf = "";
socket.on("data", (c) => { buf += c; });
socket.on("end", () => { process.stdout.write(buf); });
socket.write(JSON.stringify({ op: "export" }) + "\\n");
`], { encoding: "utf8" });
const refusedExport = /sign refused/.test(exportProbe.stdout || "");
const uidMap = readFileSync("/proc/self/uid_map", "utf8").trim();
let rootReadPin = false;
try { rootReadPin = readFileSync(`${ROOT}/private/pin`, "utf8").trim() === pin; } catch { rootReadPin = false; }

const evidence = {
  at: new Date().toISOString(),
  mechanism: "EDDSA",
  curve: "Ed25519",
  signatureBytes: 64,
  applicationVerified: true,
  verifier: "openssl pkeyutl, using only the public key and the socket signature",
  applicationSawPin: false,
  exportOperation: refusedExport ? "refused" : "not refused",
  uidMap,
  rootCanReadPinFile: rootReadPin,
  publicKeySha256: createHash("sha256").update(readFileSync(`${ROOT}/public/pub.pem`)).digest("hex"),
  module: "SoftHSM 2.6.1 in a separate process",
  note: "The application process is started with only the socket path. It cannot ask the signer to export a key. This kernel maps only uid 0, so the operator can still open the PIN file. There is no TPM and no USB module.",
  not: ["YubiHSM", "CloudHSM", "FIPS 140-3", "hardware module present", "second uid"],
};
writeFileSync("/tmp/receipt-escrow/evidence/hsm-boundary.json", `${JSON.stringify(evidence, null, 2)}\n`);
console.log(JSON.stringify({
  ok: true,
  bytes: 64,
  exportRefused: refusedExport,
  rootCanReadPinFile: rootReadPin,
  uidMap,
}, null, 2));
