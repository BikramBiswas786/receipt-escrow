// Application side. It does not know the PIN, the module, or the token path.
import { connect } from "node:net";
import { pathToFileURL } from "node:url";

const SOCK = process.env.HSM_SOCK || "/var/lib/qvitrn-hsm/sign.sock";

function fail(error) {
  const refused = error && (error.code === "ECONNREFUSED" || error.code === "ENOENT");
  return Object.assign(new Error(refused ? "the signer is not running" : (error?.message || "sign refused")), { code: error?.code || "SIGN" });
}

export function openSession() {
  return new Promise((resolve, reject) => {
    const socket = connect(SOCK);
    let buf = "";
    const waiters = [];
    let opened = false;
    const take = (line) => {
      const waiter = waiters.shift();
      if (!waiter) return;
      try {
        const body = JSON.parse(line);
        if (!body.ok) waiter.reject(new Error(body.error || "sign refused"));
        else waiter.resolve(body);
      } catch (error) {
        waiter.reject(error);
      }
    };
    socket.on("data", (chunk) => {
      buf += chunk.toString("utf8");
      while (buf.includes("\n")) {
        const line = buf.slice(0, buf.indexOf("\n"));
        buf = buf.slice(buf.indexOf("\n") + 1);
        if (line.trim()) take(line);
      }
    });
    socket.on("error", (error) => {
      if (!opened) reject(fail(error));
      else while (waiters.length) waiters.shift().reject(fail(error));
    });
    socket.on("connect", () => {
      opened = true;
      resolve({
        sign(message) {
          return new Promise((ok, no) => {
            waiters.push({ resolve: ok, reject: no });
            socket.write(`${JSON.stringify({ op: "sign", message })}\n`);
          });
        },
        ask(body) {
          return new Promise((ok, no) => {
            waiters.push({ resolve: ok, reject: no });
            socket.write(`${JSON.stringify(body)}\n`);
          });
        },
        close() { socket.end(); },
      });
    });
  });
}

export async function sign(message) {
  const session = await openSession();
  try {
    return await session.sign(message);
  } finally {
    session.close();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const message = process.argv[2] || "keel-hsm-boundary";
  try {
    const body = await sign(message);
    process.stdout.write(`${JSON.stringify({ ok: body.ok, bytes: body.bytes, signatureHex: body.signatureHex })}\n`);
  } catch (error) {
    process.stderr.write(`${error.message}\n`);
    process.exit(1);
  }
}
