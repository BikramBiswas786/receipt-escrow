#!/usr/bin/env node
/**
 * Read-only watch. Prints alive or silent. Does not submit a transaction.
 */
const vaults = [
  {
    id: "firewall-v2",
    address: "addr_test1wp4f2t45tgwza58ue2a00zcum8am7alkcp7re5ssr6e7yqg9y6x24",
    silentAt: 1798613077000,
  },
  {
    id: "original-25",
    address: "addr_test1wpmfxupj02pkjekspyu5xuwnfxtgk5waf80e8nvcdrntfaq9lmttp",
    silentAt: 1798406594000,
  },
];

async function once() {
  const now = Date.now();
  const rows = [];
  for (const vault of vaults) {
    const res = await fetch("https://preprod.koios.rest/api/v1/address_utxos", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ _addresses: [vault.address] }),
    });
    const body = await res.json();
    const lovelace = body.reduce((sum, row) => sum + BigInt(row.value), 0n);
    rows.push({
      id: vault.id,
      outputs: body.length,
      lovelace: lovelace.toString(),
      state: now >= vault.silentAt ? "silent" : "alive",
      silentAt: new Date(vault.silentAt).toISOString(),
      submit: false,
    });
  }
  console.log(JSON.stringify({ now: new Date(now).toISOString(), rows }, null, 2));
}

await once();
