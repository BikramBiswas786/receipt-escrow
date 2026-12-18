import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
process.env.KEEL_SIGNER_STATE ||= "/tmp/keel-signer-guard.json";
import {
  KoiosProvider,
  MeshTxBuilder,
  MeshWallet,
  SLOT_CONFIG_NETWORK,
  mBool,
  mConStr0,
  mConStr1,
  mConStr2,
  resolvePaymentKeyHash,
  resolvePlutusScriptAddress,
  resolveScriptHash,
  slotToBeginUnixTime,
  unixTimeToEnclosingSlot,
} from "@meshsdk/core";
import { normalizePlutusScript } from "@meshsdk/core-cst";
import { noteUsed, recoverDigest, signDigest } from "./firewall-lib.mjs";

const cfg = SLOT_CONFIG_NETWORK.preprod;
const secretsDir = "/tmp/receipt-secrets";
const words = JSON.parse(readFileSync(`${secretsDir}/wallet.json`, "utf8")).words;
const keys = JSON.parse(readFileSync(`${secretsDir}/firewall-state.json`, "utf8"));
const provider = new KoiosProvider("preprod");
const wallet = new MeshWallet({
  networkId: 0,
  fetcher: provider,
  submitter: provider,
  key: { type: "mnemonic", words },
});
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function waitTx(hash) {
  for (let i = 0; i < 40; i++) {
    await sleep(8000);
    const res = await fetch("https://preprod.koios.rest/api/v1/tx_status", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ _tx_hashes: [hash] }),
    });
    const body = await res.json();
    if (body?.[0]?.num_confirmations > 0) return;
  }
  throw new Error(`unconfirmed ${hash}`);
}

async function rows(address) {
  const res = await fetch("https://preprod.koios.rest/api/v1/address_utxos", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ _addresses: [address] }),
  });
  return res.json();
}

async function findRow(address, pred, label) {
  for (let i = 0; i < 20; i++) {
    const hit = (await rows(address)).find(pred);
    if (hit) return hit;
    await sleep(4000);
  }
  throw new Error(label);
}

const amountOf = (row) => [{ unit: "lovelace", quantity: String(row.value) }];
const datum = ({ tip, root, authorizer, beneficiary, silentAfter, heartbeats, mask = 0 }) =>
  mConStr0([
    "6b65656c",
    1,
    mConStr0([authorizer]),
    silentAfter,
    tip,
    heartbeats,
    root,
    mask,
    mConStr1([beneficiary]),
    mBool(true),
  ]);
const collateralOf = (utxos) => {
  const rich = utxos
    .filter((utxo) =>
      utxo.output.amount.some((asset) => asset.unit === "lovelace" && BigInt(asset.quantity) >= 5_000_000n),
    )
    .sort((a, b) => {
      const left = BigInt(a.output.amount.find((asset) => asset.unit === "lovelace").quantity);
      const right = BigInt(b.output.amount.find((asset) => asset.unit === "lovelace").quantity);
      return left < right ? -1 : 1;
    });
  if (!rich.length) throw new Error("no collateral");
  return rich[0];
};
const spendable = (utxos, collateral) =>
  utxos.filter(
    (utxo) =>
      utxo.input.txHash !== collateral.input.txHash ||
      utxo.input.outputIndex !== collateral.input.outputIndex,
  );
const bound = () => {
  const slot = unixTimeToEnclosingSlot(Date.now() - 120_000, cfg);
  return {
    slot,
    start: slotToBeginUnixTime(slot, cfg),
    until: unixTimeToEnclosingSlot(Date.now() + 3 * 60 * 60 * 1000, cfg),
  };
};

const lovelaceOf = (utxo) => {
  const coin = utxo.output.amount.find((asset) => asset.unit === "lovelace");
  return coin ? BigInt(coin.quantity) : 0n;
};

const address = await wallet.getChangeAddress();
let walletUtxos = await wallet.getUtxos();
if (walletUtxos.filter((utxo) => lovelaceOf(utxo) >= 5_000_000n).length < 2) {
  const split = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
  const splitUnsigned = await split
    .txOut(address, [{ unit: "lovelace", quantity: "10000000" }])
    .changeAddress(address)
    .selectUtxosFrom(walletUtxos)
    .complete();
  const splitHash = await wallet.submitTx(await wallet.signTx(splitUnsigned));
  console.log(JSON.stringify({ step: "split", splitHash }));
  await waitTx(splitHash);
  walletUtxos = await wallet.getUtxos();
}
const authorizer = resolvePaymentKeyHash(address);
const blueprint = JSON.parse(readFileSync("/tmp/receipt-escrow/on-chain/plutus.json", "utf8"));
const firewallCode = blueprint.validators.find((v) => v.title === "firewall.firewall.spend").compiledCode;
const firewallHash = resolveScriptHash(normalizePlutusScript(firewallCode, "DoubleCBOR"), "V3");
if (firewallHash !== blueprint.validators.find((v) => v.title === "firewall.firewall.spend").hash) {
  throw new Error(`firewall hash ${firewallHash} is not the Aiken hash`);
}
const firewallAddress = resolvePlutusScriptAddress({ code: normalizePlutusScript(firewallCode, "DoubleCBOR"), version: "V3" }, 0);
const applied = JSON.parse(
  execFileSync(
    "/root/.aiken/bin/aiken",
    ["blueprint", "apply", "-m", "sponsor", "-v", "sponsor", `581c${firewallHash}`],
    { cwd: "/tmp/receipt-escrow/on-chain", encoding: "utf8" },
  ),
);
const sponsorCode = applied.validators.find((v) => v.title === "sponsor.sponsor.spend").compiledCode;
const sponsorHash = resolveScriptHash(normalizePlutusScript(sponsorCode, "DoubleCBOR"), "V3");
if (sponsorHash !== applied.validators.find((v) => v.title === "sponsor.sponsor.spend").hash) {
  throw new Error(`sponsor hash ${sponsorHash} is not the Aiken hash`);
}
const sponsorAddress = resolvePlutusScriptAddress({ code: normalizePlutusScript(sponsorCode, "DoubleCBOR"), version: "V3" }, 0);
if (keys.nextHeartbeat !== 0 || keys.leaves[0].used) throw new Error("state already spent");

const { start } = bound();
const silentMain = start + 2 * 60 * 60 * 1000;
const mainDatum = datum({
  tip: keys.heartbeat.tip,
  root: keys.root,
  authorizer,
  beneficiary: sponsorHash,
  silentAfter: silentMain,
  heartbeats: keys.heartbeat.reveals.length,
});
const recoverDatum = datum({
  tip: keys.heartbeat.tip,
  root: keys.root,
  authorizer,
  beneficiary: sponsorHash,
  silentAfter: 0,
  heartbeats: 1,
});

const collateral = collateralOf(walletUtxos);
const deploy = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const deployUnsigned = await deploy
  .txOut(sponsorAddress, [{ unit: "lovelace", quantity: "20000000" }])
  .txOutInlineDatumValue(mConStr0([0]))
  .txOutReferenceScript(sponsorCode, "V3")
  .txOut(firewallAddress, [{ unit: "lovelace", quantity: "25000000" }])
  .txOutInlineDatumValue(mainDatum)
  .txOutReferenceScript(firewallCode, "V3")
  .txOut(firewallAddress, [{ unit: "lovelace", quantity: "12000000" }])
  .txOutInlineDatumValue(recoverDatum)
  .changeAddress(address)
  .selectUtxosFrom(spendable(walletUtxos, collateral))
  .complete();
const deployHash = await wallet.submitTx(await wallet.signTx(deployUnsigned));
console.log(JSON.stringify({ step: "deploy", deployHash, firewallHash, sponsorHash, firewallAddress, sponsorAddress, silentMain }));
await waitTx(deployHash);

const mainRow = await findRow(firewallAddress, (row) => row.tx_hash === deployHash && String(row.value) === "25000000", "main vault missing");
const recoverRow = await findRow(firewallAddress, (row) => row.tx_hash === deployHash && String(row.value) === "12000000", "recover vault missing");
const sponsorRow = await findRow(sponsorAddress, (row) => row.tx_hash === deployHash, "sponsor missing");

const beatBound = bound();
if (beatBound.start >= silentMain) throw new Error("silence window closed before heartbeat");
const nextDeadline = beatBound.start + 14 * 24 * 60 * 60 * 1000;
const reveal = keys.heartbeat.reveals[0];
const nextDatum = datum({
  tip: reveal,
  root: keys.root,
  authorizer,
  beneficiary: sponsorHash,
  silentAfter: nextDeadline,
  heartbeats: keys.heartbeat.reveals.length - 1,
});
const walletUtxos2 = await wallet.getUtxos();
const collateral2 = collateralOf(walletUtxos2);
const beat = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const beatUnsigned = await beat
  .spendingPlutusScriptV3()
  .txIn(mainRow.tx_hash, Number(mainRow.tx_index), amountOf(mainRow), firewallAddress)
  .txInScript(firewallCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(mConStr0([reveal, nextDeadline]))
  .spendingPlutusScriptV3()
  .txIn(sponsorRow.tx_hash, Number(sponsorRow.tx_index), amountOf(sponsorRow), sponsorAddress)
  .txInScript(sponsorCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(0)
  .txOut(firewallAddress, [{ unit: "lovelace", quantity: String(mainRow.value) }])
  .txOutInlineDatumValue(nextDatum)
  .txOut(sponsorAddress, [{ unit: "lovelace", quantity: String(BigInt(sponsorRow.value) - 1_500_000n) }])
  .txOutInlineDatumValue(mConStr0([0]))
  .invalidBefore(beatBound.slot)
  .invalidHereafter(beatBound.until)
  .changeAddress(address)
  .selectUtxosFrom(spendable(walletUtxos2, collateral2))
  .txInCollateral(collateral2.input.txHash, collateral2.input.outputIndex, collateral2.output.amount, collateral2.output.address)
  .complete();
const beatHash = await wallet.submitTx(await wallet.signTx(beatUnsigned));
console.log(JSON.stringify({ step: "heartbeat", beatHash, start: beatBound.start, nextDeadline }));
await waitTx(beatHash);
noteUsed(keys, "heartbeat");
writeFileSync(`${secretsDir}/firewall-state.json`, JSON.stringify(keys), { mode: 0o600 });

const sponsorAfter = await findRow(sponsorAddress, (row) => row.tx_hash === beatHash, "sponsor continuation missing");
const openBound = bound();
const leaf = keys.leaves[0];
const digest = recoverDigest(sponsorHash, Number(recoverRow.value), openBound.start, 0);
const signature = signDigest(leaf.secrets, digest);
const walletUtxos3 = await wallet.getUtxos();
const collateral3 = collateralOf(walletUtxos3);
const open = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const openUnsigned = await open
  .spendingPlutusScriptV3()
  .txIn(recoverRow.tx_hash, Number(recoverRow.tx_index), amountOf(recoverRow), firewallAddress)
  .txInScript(firewallCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(mConStr2([0, leaf.pubkey, signature, keys.proofs[0]]))
  .spendingPlutusScriptV3()
  .txIn(sponsorAfter.tx_hash, Number(sponsorAfter.tx_index), amountOf(sponsorAfter), sponsorAddress)
  .txInScript(sponsorCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(0)
  .txOut(sponsorAddress, [{ unit: "lovelace", quantity: String(recoverRow.value) }])
  .txOutInlineDatumValue(mConStr0([0]))
  .txOut(sponsorAddress, [{ unit: "lovelace", quantity: String(BigInt(sponsorAfter.value) - 1_500_000n) }])
  .txOutInlineDatumValue(mConStr0([0]))
  .invalidBefore(openBound.slot)
  .invalidHereafter(openBound.until)
  .changeAddress(address)
  .selectUtxosFrom(spendable(walletUtxos3, collateral3))
  .txInCollateral(collateral3.input.txHash, collateral3.input.outputIndex, collateral3.output.amount, collateral3.output.address)
  .complete();
const recoverHash = await wallet.submitTx(await wallet.signTx(openUnsigned));
console.log(JSON.stringify({ step: "recover", recoverHash, start: openBound.start }));
await waitTx(recoverHash);
noteUsed(keys, "leaf", 0);
writeFileSync(`${secretsDir}/firewall-state.json`, JSON.stringify(keys), { mode: 0o600 });

const report = {
  product: "Keel firewall",
  network: "cardano-preprod",
  deployHash,
  heartbeatHash: beatHash,
  recoverHash,
  firewallHash,
  firewallAddress,
  sponsorHash,
  sponsorAddress,
  mainLovelace: "25000000",
  recoveredLovelace: "12000000",
  beneficiary: sponsorHash,
  requireScript: true,
  recoveryRoot: keys.root,
  referenceScript: "The deploy transaction stores the firewall script as a reference script. Its hash is the payment credential.",
  collateral: "A verification-key collateral UTxO is still required by Cardano. It holds dust, not the vault.",
  stuckProbe: {
    note: "An earlier lock used Mesh's unwrapped script hash. Those outputs are not the vault and are not spendable.",
    tx: "611bc78f8469b6608a9e6f0d87992f61972f9641714defeb722904210ec18026",
  },
  whatItIsNot: ["ML-DSA", "a protocol fee", "a quantum-safe ledger", "an external audit"],
};
writeFileSync("/tmp/receipt-escrow/evidence/firewall-preprod.json", JSON.stringify(report, null, 2));
console.log(JSON.stringify({ step: "done", deployHash, beatHash, recoverHash }));
