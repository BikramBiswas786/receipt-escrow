// Application side. It does not know the PIN, the module, or the token path.
import { connect } from "node:net";
import { pathToFileURL } from "node:url";

const SOCK = process.env.HSM_SOCK || "/var/lib/qvitrn-hsm/sign.sock";

export function sign(message) {
  return new Promise((resolve, reject) => {
    const socket = connect(SOCK);
    let buf = "";
    socket.on("data", (chunk) => { buf += chunk; });
    socket.on("error", (error) => {
      const refused = error.code === "ECONNREFUSED" || error.code === "ENOENT";
      reject(Object.assign(new Error(refused ? "the signer is not running" : error.message), { code: error.code || "SIGN" }));
    });
    socket.on("end", () => {
      try {
        const body = JSON.parse(buf);
        if (!body.ok) reject(new Error(body.error || "sign refused"));
        else resolve(body);
      } catch (error) {
        reject(error);
      }
    });
    socket.write(`${JSON.stringify({ op: "sign", message })}\n`);
  });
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
