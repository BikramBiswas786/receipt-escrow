#!/usr/bin/env node
// Publish continuity_owned and midnight_gate as reference scripts.
// Locks only the minimum to carry the script. Does not open a vault.
import { readFileSync } from "node:fs";
import { KoiosProvider, MeshTxBuilder, MeshWallet } from "@meshsdk/core";
import { scriptHashToBech32 } from "@meshsdk/core-cst";

const words = JSON.parse(readFileSync("/tmp/receipt-secrets/wallet.json","utf8")).words;
const provider = new KoiosProvider("preprod");
const wallet = new MeshWallet({ networkId: 0, fetcher: provider, submitter: provider, key: { type: "mnemonic", words } });
const blueprint = JSON.parse(readFileSync("/tmp/receipt-escrow/on-chain/plutus.json","utf8"));
function codeOf(title) {
  const v = blueprint.validators.find(x => x.title === title);
  if (!v) throw new Error("missing " + title);
  return { code: v.compiledCode, hash: v.hash };
}
const owned = codeOf("continuity_owned.continuity_owned.spend");
const gate = codeOf("midnight_gate.midnight_gate.spend");
const address = await wallet.getChangeAddress();
const utxos = await wallet.getUtxos();
const collateral = utxos.find(u => u.output.amount.some(a => a.unit === "lovelace" && BigInt(a.quantity) >= 5_000_000n && BigInt(a.quantity) <= 20_000_000n));
if (!collateral) throw new Error("no collateral");
const spendable = utxos.filter(u => u.input.txHash !== collateral.input.txHash || u.input.outputIndex !== collateral.input.outputIndex);
const ownedAddr = scriptHashToBech32(owned.hash, 0);
const gateAddr = scriptHashToBech32(gate.hash, 0);
console.log(JSON.stringify({ step: "plan", owned: owned.hash, gate: gate.hash }));
const tx = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const unsigned = await tx
  .txOut(ownedAddr, [{ unit: "lovelace", quantity: "6000000" }])
  .txOutReferenceScript(owned.code, "V3")
  .txOut(gateAddr, [{ unit: "lovelace", quantity: "6000000" }])
  .txOutReferenceScript(gate.code, "V3")
  .changeAddress(address)
  .selectUtxosFrom(spendable)
  .txInCollateral(collateral.input.txHash, collateral.input.outputIndex, collateral.output.amount, collateral.output.address)
  .complete();
const signed = await wallet.signTx(unsigned, true);
const hash = await wallet.submitTx(signed);
console.log(JSON.stringify({ step: "submitted", hash, owned: owned.hash, gate: gate.hash }));
