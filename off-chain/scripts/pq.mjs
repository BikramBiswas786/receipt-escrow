#!/usr/bin/env node
/**
 * ML-DSA-65 custody signature. NIST FIPS 204 via @noble/post-quantum.
 *
 * This is not an on-chain verifier. Cardano does not check this signature.
 * The on-chain cold path is still Winternitz. The hot path is still Ed25519.
 * Not FIPS 140-3. Not a certification. Not a quantum-safe ledger.
 */
import { ml_dsa65 } from "@noble/post-quantum/ml-dsa.js";
import { blake2b } from "@noble/hashes/blake2b";
import { bytesToHex, randomBytes } from "@noble/hashes/utils";
import { pathToFileURL } from "node:url";

export const ALG = "ML-DSA-65";

export function generate(seed = randomBytes(32)) {
  if (seed.length !== 32) throw new Error("ML-DSA seed must be 32 bytes");
  const keys = ml_dsa65.keygen(seed);
  return {
    alg: ALG,
    publicKey: keys.publicKey,
    secretKey: keys.secretKey,
  };
}

export function sign(message, secretKey) {
  return ml_dsa65.sign(message, secretKey);
}

export function verify(signature, message, publicKey) {
  return ml_dsa65.verify(signature, message, publicKey);
}

export function commit(publicKey) {
  return bytesToHex(blake2b(publicKey, { dkLen: 32 }));
}

export function publicView(keys) {
  return {
    alg: ALG,
    publicKey: bytesToHex(keys.publicKey),
    commit: commit(keys.publicKey),
    not: ["on-chain ML-DSA", "FIPS 140-3", "a quantum-safe ledger"],
  };
}

function selftest() {
  const keys = generate();
  const message = new TextEncoder().encode("keel-mldsa65");
  const signature = sign(message, keys.secretKey);
  if (!verify(signature, message, keys.publicKey)) throw new Error("verify failed");
  if (verify(signature, new TextEncoder().encode("other"), keys.publicKey)) {
    throw new Error("wrong message verified");
  }
  const view = publicView(keys);
  if (JSON.stringify(view).includes(bytesToHex(keys.secretKey))) {
    throw new Error("public view contained the secret");
  }
  console.log(
    JSON.stringify(
      {
        alg: ALG,
        publicBytes: keys.publicKey.length,
        signatureBytes: signature.length,
        verify: true,
        wrongMessage: false,
        commit: view.commit,
        onChain: "Winternitz still. This signature is off-chain.",
      },
      null,
      2,
    ),
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  selftest();
}
