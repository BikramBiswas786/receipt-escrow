import { bytesToHex } from "@noble/hashes/utils";
import { HASHES, leaf } from "./ggm-tree.mjs";

export function derive(hashName, root, confirmedIndex) {
  const hash = HASHES[hashName];
  if (!hash) throw new Error("unknown hash");
  if (confirmedIndex < 0 || confirmedIndex > 15) throw new Error("confirmed index out of range");
  return {
    hash: hashName,
    confirmedIndex,
    leaf: bytesToHex(leaf(hash, root, confirmedIndex)),
    next: confirmedIndex < 15 ? bytesToHex(leaf(hash, root, confirmedIndex + 1)) : null,
  };
}

export async function confirmedFromKoios(address) {
  const res = await fetch("https://preprod.koios.rest/api/v1/address_utxos", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ _addresses: [address] }),
  });
  const rows = await res.json();
  return { outputs: rows.length, lovelace: rows.reduce((sum, row) => sum + BigInt(row.value), 0n).toString() };
}
