import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex, randomBytes } from "@noble/hashes/utils";

/** Winternitz one-time signature, w = 16, one-byte message, four chains.
 *  Matches archive/on-chain/lib/wots.ak. A key signs once. Reuse is unsafe.
 */
export const W = 16;
export const CHAINS = 4;

export type WotsKey = {
  publicKey: string[];
  secrets: string[];
};

function hashN(bytes: Uint8Array, n: number): Uint8Array {
  let out = bytes;
  for (let i = 0; i < n; i++) out = keccak_256(out);
  return out;
}

function digit(message: number, index: number): number {
  return index === 0 ? Math.floor(message / 16) : message % 16;
}

function expectedDigit(message: number, index: number): number {
  const c = (W - 1 - digit(message, 0)) + (W - 1 - digit(message, 1));
  if (index === 0) return digit(message, 0);
  if (index === 1) return digit(message, 1);
  if (index === 2) return Math.floor(c / 16);
  return c % 16;
}

export function keygen(): WotsKey {
  const secrets = [0, 1, 2, 3].map(() => randomBytes(32));
  return {
    publicKey: secrets.map((sk) => bytesToHex(hashN(sk, W - 1))),
    secrets: secrets.map((sk) => bytesToHex(sk)),
  };
}

export function sign(secretsHex: string[], message: number): string[] {
  if (message < 0 || message > 255) throw new Error("message must be 0..255");
  if (secretsHex.length !== CHAINS) throw new Error("need 4 secrets");
  return secretsHex.map((hex, i) => {
    const sk = Uint8Array.from(hex.match(/.{2}/g)!.map((b) => parseInt(b, 16)));
    return bytesToHex(hashN(sk, expectedDigit(message, i)));
  });
}

export function verify(publicKey: string[], signature: string[], message: number): boolean {
  if (publicKey.length !== CHAINS || signature.length !== CHAINS) return false;
  if (message < 0 || message > 255) return false;
  return publicKey.every((pk, i) => {
    const sig = Uint8Array.from(signature[i].match(/.{2}/g)!.map((b) => parseInt(b, 16)));
    const steps = W - 1 - expectedDigit(message, i);
    return bytesToHex(hashN(sig, steps)) === pk;
  });
}

/** The three calls a treasury integration uses. Chain submission stays in the deploy scripts. */
export const keel = {
  /** Generate a one-time key. Store secrets in a KMS. Never commit them. */
  lockTreasury(): WotsKey {
    return keygen();
  },
  /** Sign a one-byte release message. Burns this key. */
  rotateQuantumKey(secrets: string[], message = 0xa5): string[] {
    return sign(secrets, message);
  },
  /** Check a signature against the public key that was locked in the datum. */
  emergencyMigrate(publicKey: string[], signature: string[], message: number): boolean {
    return verify(publicKey, signature, message);
  },
};
