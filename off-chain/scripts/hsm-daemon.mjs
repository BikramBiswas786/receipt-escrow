// Signer process. Accepts {op:"sign"} and returns a signature.
// There is no export operation. The PIN is read here and is not written to the socket.
import { createServer } from "node:net";
import { execFileSync } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, unlinkSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { assertHardwareClass, tokenReport } from "./hsm-class.mjs";

const SOCK = process.env.HSM_SOCK || "/var/lib/qvitrn-hsm/sign.sock";
const LIB = process.env.HSM_MODULE;
const TOOL = process.env.HSM_TOOL || "pkcs11-tool";
const PIN = readFileSync(process.env.HSM_PIN_FILE, "utf8").trim();
const ID = process.env.HSM_KEY_ID || "21";
if (!LIB || !PIN) throw new Error("signer is missing its module or PIN file");
if (process.env.KEEL_HSM_CLASS === "hardware" || process.env.HSM_CLASS === "hardware") {
  assertHardwareClass(tokenReport({ module: LIB, tool: TOOL }));
}

mkdirSync(dirname(SOCK), { recursive: true });
try { unlinkSync(SOCK); } catch { /* first start */ }

const server = createServer((socket) => {
  let buf = "";
  const reply = (body) => {
    if (!socket.writable) return;
    socket.write(`${JSON.stringify(body)}\n`);
  };
  socket.on("data", (chunk) => {
    buf += chunk.toString("utf8");
    while (buf.includes("\n")) {
      const line = buf.slice(0, buf.indexOf("\n"));
      buf = buf.slice(buf.indexOf("\n") + 1);
      if (!line.trim()) continue;
      try {
        const body = JSON.parse(line);
        if (body.op !== "sign") throw new Error("only sign is served");
        const message = Buffer.from(String(body.message || ""), "utf8");
        if (message.length < 1 || message.length > 256) throw new Error("message length");
        const dir = join("/tmp", `hsm-sign-${process.pid}`);
        mkdirSync(dir, { recursive: true, mode: 0o700 });
        const input = join(dir, "msg");
        const output = join(dir, "sig");
        writeFileSync(input, message, { mode: 0o600 });
        execFileSync(TOOL, [
          "--module", LIB,
          "--login",
          "--pin", PIN,
          "--token-label", "keel-hsm",
          "--sign",
          "--id", ID,
          "--mechanism", "EDDSA",
          "--input-file", input,
          "--output-file", output,
        ], { stdio: ["ignore", "ignore", "pipe"] });
        const signature = readFileSync(output);
        reply({ ok: true, bytes: signature.length, signatureHex: signature.toString("hex") });
      } catch {
        reply({ ok: false, error: "sign refused" });
      }
    }
  });
});

server.listen(SOCK, () => {
  const mode = process.env.HSM_SOCK_MODE ? Number(process.env.HSM_SOCK_MODE) : 0o600;
  chmodSync(SOCK, mode);
});
