// Public signer. A normal Linux root creates two users.
// qvitrn-hsm holds the PIN and the token. qvitrn-app only has the socket.
// A host that cannot enter a second uid exits 2.
import { spawn, spawnSync } from "node:child_process";
import { accessSync, chmodSync, constants, mkdirSync, openSync, readFileSync, writeFileSync } from "node:fs";
import { createHash, randomBytes } from "node:crypto";
import { fileURLToPath } from "node:url";
import { setTimeout as sleep } from "node:timers/promises";

if (process.getuid() !== 0) {
  const elevated = spawnSync("sudo", ["-n", "env", `PATH=${process.env.PATH}`, "node", ...process.argv.slice(1)], { stdio: "inherit" });
  process.exit(elevated.status ?? 1);
}

function rangeOf(text) {
  const parts = text.trim().split(/\s+/).map(Number);
  return parts.length >= 3 ? parts[2] : 0;
}
function which(name) {
  const found = spawnSync("sh", ["-c", `command -v ${name}`], { encoding: "utf8" });
  return found.status === 0 ? found.stdout.trim() : "";
}
function ensure(name) {
  const probe = spawnSync("id", ["-u", name], { encoding: "utf8" });
  if (probe.status === 0) return Number(probe.stdout.trim());
  const home = `/var/lib/${name}`;
  const made = spawnSync("useradd", ["--system", "--create-home", "--home-dir", home, "--shell", "/usr/sbin/nologin", name], { encoding: "utf8" });
  if (made.status !== 0) throw new Error(`useradd ${name} failed: ${(made.stderr || "").slice(0, 180)}`);
  return Number(spawnSync("id", ["-u", name], { encoding: "utf8" }).stdout.trim());
}

const uidMap = readFileSync("/proc/self/uid_map", "utf8").trim();
const util = which("softhsm2-util");
const tool = which("pkcs11-tool");
const libs = [
  "/usr/lib/softhsm/libsofthsm2.so",
  "/usr/lib/x86_64-linux-gnu/softhsm/libsofthsm2.so",
  "/usr/lib/x86_64-linux-gnu/libsofthsm2.so",
];
const lib = libs.find((path) => { try { accessSync(path, constants.R_OK); return true; } catch { return false; } });
if (process.getuid() !== 0 || rangeOf(uidMap) < 1000 || !util || !tool || !lib) {
  console.log(JSON.stringify({
    publicReady: false,
    uidMap,
    softhsm: Boolean(util && lib),
    pkcs11Tool: Boolean(tool),
    reason: "Needs a normal Linux root, softhsm2, and opensc. This sandbox is not that host.",
  }));
  process.exit(2);
}

const hsm = "qvitrn-hsm";
const app = "qvitrn-app";
const hsmUid = ensure(hsm);
const appUid = ensure(app);
spawnSync("usermod", ["-a", "-G", app, hsm]);
const root = "/var/lib/qvitrn-hsm";
mkdirSync(`${root}/private/tokens`, { recursive: true });
mkdirSync(`${root}/public`, { recursive: true });
const pin = randomBytes(18).toString("base64url");
const soPin = randomBytes(18).toString("base64url");
writeFileSync(`${root}/private/softhsm2.conf`, "directories.tokendir = /var/lib/qvitrn-hsm/private/tokens\nobjectstore.backend = file\nlog.level = ERROR\n");
writeFileSync(`${root}/private/pin`, `${pin}\n`, { mode: 0o400 });
spawnSync("chown", ["-R", `${hsm}:${hsm}`, `${root}/private`]);
spawnSync("chmod", ["0700", `${root}/private`]);
spawnSync("chmod", ["0755", root, `${root}/public`]);
spawnSync("chown", ["-R", `${hsm}:${hsm}`, root]);

const help = spawnSync(tool, ["--help"], { encoding: "utf8" });
const pinArgs = help.stdout.includes("pin-source") || help.stderr.includes("pin-source")
  ? ["--pin-source", `file:${root}/private/pin`]
  : ["--pin", pin];
const env = { ...process.env, HOME: root, SOFTHSM2_CONF: `${root}/private/softhsm2.conf` };
const run = (args) => {
  const result = spawnSync("runuser", ["--preserve-environment", "-u", hsm, "--", ...args], { env, encoding: "utf8" });
  if (result.status !== 0) {
    const text = `${result.stderr || result.stdout || ""}`.split(pin).join("[redacted]").split(soPin).join("[redacted]");
    throw new Error(text.slice(0, 400));
  }
};
run([util, "--init-token", "--free", "--label", "keel-hsm", "--so-pin", soPin, "--pin", pin]);
let generated = false;
let last = "";
for (const keyType of ["EC:ed25519", "EC:edwards25519"]) {
  const result = spawnSync("runuser", ["--preserve-environment", "-u", hsm, "--", tool, "--module", lib, "--login", ...pinArgs, "--token-label", "keel-hsm", "--keypairgen", "--key-type", keyType, "--id", "21", "--label", "keel-hsm-ed25519", "--usage-sign", "--sensitive", "--private"], { env, encoding: "utf8" });
  if (result.status === 0) { generated = true; break; }
  last = `${result.stderr || result.stdout || ""}`.split(pin).join("[redacted]");
}
if (!generated) throw new Error(last.slice(0, 400));
run([tool, "--module", lib, "--login", ...pinArgs, "--token-label", "keel-hsm", "--read-object", "--type", "pubkey", "--id", "21", "--output-file", `${root}/public/pub.pem`]);
spawnSync("chmod", ["0444", `${root}/public/pub.pem`]);

function expose(file) {
  const resolved = spawnSync("readlink", ["-f", file], { encoding: "utf8" }).stdout.trim() || file;
  const parts = resolved.split("/").filter(Boolean);
  let cur = "";
  for (const part of parts.slice(0, -1)) {
    cur += `/${part}`;
    spawnSync("chmod", ["a+x", cur]);
  }
  spawnSync("chmod", ["a+r", resolved]);
}
const daemonPath = fileURLToPath(new URL("./hsm-daemon.mjs", import.meta.url));
const clientPath = fileURLToPath(new URL("./hsm-client.mjs", import.meta.url));
expose(process.execPath);
expose(daemonPath);
expose(clientPath);
let walk = fileURLToPath(new URL("../../", import.meta.url));
const { dirname } = await import("node:path");
while (walk !== "/") {
  spawnSync("chmod", ["a+x", walk]);
  walk = dirname(walk);
}
const logFd = openSync("/tmp/hsm-daemon.log", "w");
const daemon = spawn("runuser", ["--preserve-environment", "-u", hsm, "--", "node", daemonPath], {
  env: { ...env, HSM_MODULE: lib, HSM_TOOL: tool, HSM_PIN_FILE: `${root}/private/pin`, HSM_SOCK: `${root}/sign.sock`, HSM_KEY_ID: "21" },
  detached: true,
  stdio: ["ignore", logFd, logFd],
});
daemon.unref();
let up = false;
for (let i = 0; i < 40 && !up; i += 1) {
  await sleep(150);
  up = spawnSync("test", ["-S", `${root}/sign.sock`]).status === 0;
}
if (!up) {
  const log = readFileSync("/tmp/hsm-daemon.log", "utf8").split(pin).join("[redacted]").slice(-500);
  throw new Error(`signer socket did not appear: ${log}`);
}
spawnSync("chgrp", [app, `${root}/sign.sock`]);
spawnSync("chmod", ["0660", `${root}/sign.sock`]);
spawnSync("chgrp", [app, root]);
spawnSync("chmod", ["0710", root]);

const message = "keel-public-signer";
const client = spawnSync("runuser", ["--preserve-environment", "-u", app, "--", "node", clientPath, message], {
  encoding: "utf8",
  env: { PATH: process.env.PATH, HOME: "/var/lib/qvitrn-app", HSM_SOCK: `${root}/sign.sock` },
});
if (client.status !== 0) throw new Error((client.stderr || "app client failed").slice(0, 300));
if ((client.stdout || "").includes(pin)) throw new Error("the application saw the PIN");
const body = JSON.parse(client.stdout);
writeFileSync("/tmp/hsm-public-msg", message);
writeFileSync("/tmp/hsm-public-sig", Buffer.from(body.signatureHex, "hex"));
spawnSync("chown", [`${app}:${app}`, "/tmp/hsm-public-msg", "/tmp/hsm-public-sig"]);
const verified = spawnSync("runuser", ["-u", app, "--", "openssl", "pkeyutl", "-verify", "-pubin", "-inkey", `${root}/public/pub.pem`, "-rawin", "-in", "/tmp/hsm-public-msg", "-sigfile", "/tmp/hsm-public-sig"]);
if (verified.status !== 0) throw new Error("the application user could not verify the signature");
const opened = spawnSync("runuser", ["-u", app, "--", "cat", `${root}/private/pin`], { encoding: "utf8" });
if (opened.status === 0) throw new Error("the application user read the PIN");

const evidence = {
  at: new Date().toISOString(),
  publicReady: true,
  uidMap,
  signerUid: hsmUid,
  applicationUid: appUid,
  mechanism: "EDDSA",
  curve: "Ed25519",
  signatureBytes: body.bytes,
  applicationVerified: true,
  applicationCouldReadPin: false,
  publicKeySha256: createHash("sha256").update(readFileSync(`${root}/public/pub.pem`)).digest("hex"),
  module: "SoftHSM behind a socket the application user can write to and cannot read through",
  note: "Two system users on a normal Linux host. SoftHSM is still a software token. Not a YubiHSM, not CloudHSM, not FIPS 140-3.",
  not: ["YubiHSM", "CloudHSM", "FIPS 140-3", "hardware module"],
};
writeFileSync(fileURLToPath(new URL("../../evidence/hsm-public.json", import.meta.url)), `${JSON.stringify(evidence, null, 2)}\n`);
console.log(JSON.stringify({ publicReady: true, signerUid: hsmUid, applicationUid: appUid, bytes: body.bytes }));
