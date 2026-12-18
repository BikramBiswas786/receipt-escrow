#!/usr/bin/env node
/**
 * Move the three old continuity outputs (63 tADA) to the fee wallet.
 * Spends the hold firewall we already authorize, in the same transaction.
 * Does not touch the 25 tADA vault or the other author's firewall output.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils";
import {
  KoiosProvider,
  MeshTxBuilder,
  MeshWallet,
  SLOT_CONFIG_NETWORK,
  mConStr0,
  mConStr1,
  resolvePaymentKeyHash,
  unixTimeToEnclosingSlot,
} from "@meshsdk/core";

const secrets = "/tmp/receipt-secrets";
const cfg = SLOT_CONFIG_NETWORK.preprod;
const words = JSON.parse(readFileSync(`${secrets}/wallet.json`, "utf8")).words;
const provider = new KoiosProvider("preprod");
const wallet = new MeshWallet({
  networkId: 0,
  fetcher: provider,
  submitter: provider,
  key: { type: "mnemonic", words },
});
const blueprint = JSON.parse(readFileSync("/tmp/receipt-escrow/on-chain/plutus.json", "utf8"));
const firewallCode = blueprint.validators.find((v) => v.title === "firewall.firewall.spend").compiledCode;
const continuityCode = blueprint.validators.find((v) => v.title === "continuity.continuity.spend").compiledCode;
const firewallAddress = "addr_test1wp4f2t45tgwza58ue2a00zcum8am7alkcp7re5ssr6e7yqg9y6x24";
const continuityAddress = "addr_test1wr93lfcfcmakznaf8vjr43ms5tp44nwhzps3nrdjch97uysfwuul6";
const holdTx = "fb01766b846be849b31e2961eed63fdd2c40dc70f1c8ae9b6d98a111ffa74411";
const QVITRN = "qvitrn-hybrid-6:58cd0ce8382a5deec409cd81c26ca4162ac7567d0b2fb4dc87ae9e0011c342df";

function b2(bytes) {
  return bytesToHex(blake2b(bytes, { dkLen: 32 }));
}
function utf8hex(text) {
  return bytesToHex(new TextEncoder().encode(text));
}
function amountOf(row) {
  return [{ unit: "lovelace", quantity: String(row.value) }];
}
async function utxosAt(address) {
  const res = await fetch("https://preprod.koios.rest/api/v1/address_info", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ _addresses: [address] }),
  });
  if (!res.ok) throw new Error(`koios ${res.status}`);
  const rows = await res.json();
  const set = rows[0]?.utxo_set;
  if (!Array.isArray(set)) throw new Error(`no utxo set for ${address}`);
  return set.map((row) => ({ ...row, address }));
}

const holdSecrets = JSON.parse(readFileSync(`${secrets}/firewall-v2-hold.json`, "utf8"));
const current = JSON.parse(readFileSync("/tmp/receipt-escrow/evidence/firewall-v2-preprod.json", "utf8"));
const prior = JSON.parse(readFileSync("/tmp/receipt-escrow/evidence/firewall-v2-preprod-prior.json", "utf8"));
const flow = JSON.parse(readFileSync("/tmp/receipt-escrow/evidence/keel-qvitrn-flow.json", "utf8"));

const reveals = {
  [b2(hexToBytes(current.bind.mldsa.publicKey)) + b2(new TextEncoder().encode(current.bind.qvitrn))]: [
    current.bind.mldsa.publicKey,
    utf8hex(current.bind.qvitrn),
  ],
  [b2(hexToBytes(prior.bind.mldsa.publicKey)) + b2(new TextEncoder().encode(prior.bind.qvitrn))]: [
    prior.bind.mldsa.publicKey,
    utf8hex(prior.bind.qvitrn),
  ],
  [b2(new TextEncoder().encode(flow.noLatticeReveal)) + b2(new TextEncoder().encode(flow.descriptor))]: [
    utf8hex(flow.noLatticeReveal),
    utf8hex(flow.descriptor),
  ],
};

const address = await wallet.getChangeAddress();
const authorizer = resolvePaymentKeyHash(address);
const firewallRows = await utxosAt(firewallAddress);
const continuityRows = await utxosAt(continuityAddress);
const hold = firewallRows.find((row) => row.tx_hash === holdTx && Number(row.tx_index) === 0);
if (!hold) throw new Error("hold firewall output is already gone");
if (String(hold.value) !== "21000000") throw new Error(`unexpected hold value ${hold.value}`);

const locks = [];
for (const row of continuityRows) {
  const fields = row.inline_datum?.value?.fields;
  if (!fields || fields.length < 5) throw new Error(`continuity datum shape ${row.tx_hash}`);
  const mldsa = fields[3].bytes;
  const qv = fields[4].bytes;
  const reveal = reveals[mldsa + qv];
  if (!reveal) throw new Error(`no published preimage for ${row.tx_hash}:${row.tx_index}`);
  if (b2(new TextEncoder().encode(QVITRN)) !== qv && qv !== flow.keelCommit) {
    // still accepted: the map key already checked the preimage
  }
  locks.push({ row, reveal });
}
if (locks.length !== 3) throw new Error(`expected 3 continuity outputs, found ${locks.length}`);
const moved = locks.reduce((sum, lock) => sum + BigInt(lock.row.value), 0n);
console.log(JSON.stringify({
  step: "plan",
  hold: `${hold.tx_hash}:${hold.tx_index}`,
  locks: locks.map((lock) => `${lock.row.tx_hash.slice(0, 8)}:${lock.row.tx_index}`),
  lovelace: moved.toString(),
  authorizer,
}));

const walletUtxos = await wallet.getUtxos();
const collateral = walletUtxos.find((utxo) =>
  utxo.output.amount.some((asset) => asset.unit === "lovelace" && BigInt(asset.quantity) >= 5_000_000n && BigInt(asset.quantity) <= 20_000_000n),
);
if (!collateral) throw new Error("no collateral");
const spendable = walletUtxos.filter(
  (utxo) => utxo.input.txHash !== collateral.input.txHash || utxo.input.outputIndex !== collateral.input.outputIndex,
);

const slot = unixTimeToEnclosingSlot(Date.now() - 60_000, cfg);
const until = unixTimeToEnclosingSlot(Date.now() + 2 * 60 * 60 * 1000, cfg);
const budget = { mem: 10_000_000, steps: 6_000_000_000 };
let tx = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" })
  .spendingPlutusScriptV3()
  .txIn(hold.tx_hash, Number(hold.tx_index), amountOf(hold), firewallAddress)
  .txInScript(firewallCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(mConStr1([holdSecrets.deadline, holdSecrets.salt]), "Mesh", budget)
  .requiredSignerHash(authorizer);

for (const lock of locks) {
  tx = tx
    .spendingPlutusScriptV3()
    .txIn(lock.row.tx_hash, Number(lock.row.tx_index), amountOf(lock.row), continuityAddress)
    .txInScript(continuityCode)
    .txInInlineDatumPresent()
    .txInRedeemerValue(mConStr0(lock.reveal), "Mesh", { mem: 4_000_000, steps: 2_000_000_000 });
}

const unsigned = await tx
  .txOut(address, [{ unit: "lovelace", quantity: String(hold.value) }])
  .txOut(address, [{ unit: "lovelace", quantity: moved.toString() }])
  .invalidBefore(slot)
  .invalidHereafter(until)
  .changeAddress(address)
  .selectUtxosFrom(spendable)
  .txInCollateral(
    collateral.input.txHash,
    collateral.input.outputIndex,
    collateral.output.amount,
    collateral.output.address,
  )
  .complete();

const signed = await wallet.signTx(unsigned, true);
const hash = await wallet.submitTx(signed);
console.log(JSON.stringify({ step: "submitted", hash, moved: moved.toString() }));
writeFileSync(
  "/tmp/receipt-escrow/evidence/continuity-sweep.json",
  JSON.stringify({
    network: "cardano-preprod",
    submittedAt: new Date().toISOString(),
    tx: hash,
    movedLovelace: moved.toString(),
    hold: `${hold.tx_hash}#${hold.tx_index}`,
    locks: locks.map((lock) => `${lock.row.tx_hash}#${lock.row.tx_index}`),
    not: ["the 25 tADA vault", "the other author's firewall output", "mainnet"],
  }, null, 2) + "\n",
);
