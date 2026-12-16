#!/usr/bin/env node
/**
 * Watch the preprod vaults. Writes a continuity report.
 * Submits nothing unless KEEL_SUBMIT=1 and the vault is already silent.
 */
import { writeFileSync } from "node:fs";

const vaults = [
  {
    id: "firewall-v2",
    script: "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201",
    address: "addr_test1wp4f2t45tgwza58ue2a00zcum8am7alkcp7re5ssr6e7yqg9y6x24",
    silentAt: 1798613077000,
  },
  {
    id: "original-25",
    script: "769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4",
    address: "addr_test1wpmfxupj02pkjekspyu5xuwnfxtgk5waf80e8nvcdrntfaq9lmttp",
    silentAt: 1798406594000,
  },
];

async function readVaults() {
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
    const silent = now >= vault.silentAt;
    rows.push({
      id: vault.id,
      script: vault.script,
      outputs: body.length,
      lovelace: lovelace.toString(),
      state: silent ? "silent" : "alive",
      silentAt: new Date(vault.silentAt).toISOString(),
      submit: process.env.KEEL_SUBMIT === "1" && silent,
    });
  }
  return { now: new Date(now).toISOString(), rows };
}

function pdf(text) {
  const lines = text.split("\n").slice(0, 40);
  const body = lines.map((line, i) => `1 0 0 1 72 ${740 - i * 16} Tm (${line.replace(/[()\\]/g, "")}) Tj`).join("\n");
  const stream = `BT /F1 11 Tf\n${body}\nET`;
  const objects = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
    `<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`,
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
  ];
  let out = "%PDF-1.4\n";
  const offsets = [0];
  objects.forEach((obj, i) => {
    offsets.push(out.length);
    out += `${i + 1} 0 obj\n${obj}\nendobj\n`;
  });
  const xref = out.length;
  out += `xref\n0 ${objects.length + 1}\n`;
  out += "0000000000 65535 f \n";
  for (let i = 1; i < offsets.length; i++) out += `${String(offsets[i]).padStart(10, "0")} 00000 n \n`;
  out += `trailer << /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF`;
  return out;
}

const report = await readVaults();
report.product = "keel-continuity";
report.midnightBound = "08a36527c0e57804c42e126e2a9bffddb0379e0058898277e8bf3bd99d400fe4";
report.recover = "02b499a70d0cf236868052aab0477d49c4038c2f920fe10a698b7b94c64b4919";
report.note = "No recovery was broadcast. A vault still inside its silence window is not spent.";
const jsonPath = new URL("../../evidence/continuity-report.json", import.meta.url);
const pdfPath = new URL("../../evidence/continuity-report.pdf", import.meta.url);
writeFileSync(jsonPath, JSON.stringify(report, null, 2) + "\n");
const lines = [
  "Keel continuity report",
  report.now,
  ...report.rows.map((row) => `${row.id} ${row.state} ${row.lovelace} lovelace submit=${row.submit}`),
  `midnightBound ${report.midnightBound}`,
];
writeFileSync(pdfPath, pdf(lines.join("\n")));
console.log(JSON.stringify(report, null, 2));
if (process.env.KEEL_SUBMIT === "1" && report.rows.every((row) => row.state !== "silent")) {
  console.error("refused: no vault is silent");
  process.exit(2);
}
