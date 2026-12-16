// Historical deployer. Validator source is archive/on-chain/validators/wots_vault.ak.
// A fresh `aiken build` does not emit wots_vault.wots_vault.spend.
import { readFileSync, writeFileSync } from "node:fs";
import { createHash, randomBytes } from "node:crypto";
import {
  KoiosProvider,
  MeshTxBuilder,
  MeshWallet,
  mBool,
  mConStr0,
  mConStr1,
  resolvePlutusScriptAddress,
  resolveScriptHash,
} from "@meshsdk/core";

const W = 16;
function keccak(bytes) {
  return createHash("sha3-256").update(bytes).digest();
}
function hashN(bytes, n) {
  let out = bytes;
  for (let i = 0; i < n; i++) out = keccak(out);
  return out;
}

const words = JSON.parse(readFileSync("/tmp/receipt-secrets/wallet.json", "utf8")).words;
const provider = new KoiosProvider("preprod");
const wallet = new MeshWallet({
  networkId: 0,
  fetcher: provider,
  submitter: provider,
  key: { type: "mnemonic", words },
});
const address = await wallet.getChangeAddress();
const bp = JSON.parse(readFileSync(new URL("../../blueprint/plutus.json", import.meta.url), "utf8"));
const compiled = bp.validators.find((v) => v.title === "wots_vault.wots_vault.spend").compiledCode;
const scriptHash = resolveScriptHash(compiled, "V3");
const scriptAddress = resolvePlutusScriptAddress({ code: compiled, version: "V3" }, 0);

const secrets = [0, 1, 2, 3].map(() => randomBytes(32));
const publicKey = secrets.map((sk) => hashN(sk, W - 1).toString("hex"));
const unlockAfter = Date.now() + 14 * 24 * 60 * 60 * 1000;
// Release pays this same script, so the funds do not land on an Ed25519 key.
const datum = mConStr0([
  publicKey,
  mConStr1([scriptHash]),
  unlockAfter,
  mBool(true),
]);

const utxos = await wallet.getUtxos();
if (!utxos.length) throw new Error("wallet has no UTxOs");
const collateral = utxos[0];
const tx = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const unsigned = await tx
  .txOut(scriptAddress, [{ unit: "lovelace", quantity: "20000000" }])
  .txOutInlineDatumValue(datum)
  .txOutReferenceScript(compiled, "V3")
  .changeAddress(address)
  .selectUtxosFrom(utxos)
  .txInCollateral(
    collateral.input.txHash,
    collateral.input.outputIndex,
    collateral.output.amount,
    collateral.output.address,
  )
  .complete();
const signed = await wallet.signTx(unsigned);
const txHash = await wallet.submitTx(signed);
const record = {
  scriptHash,
  scriptAddress,
  publicKey,
  beneficiary: scriptHash,
  requireScript: true,
  unlockAfter,
  lockedLovelace: "20000000",
  txHash,
  referenceScript: true,
};
writeFileSync(
  "/tmp/receipt-secrets/wots-lock.json",
  JSON.stringify({ ...record, secrets: secrets.map((s) => s.toString("hex")) }, null, 2),
  { mode: 0o600 },
);
console.log(JSON.stringify(record, null, 2));
