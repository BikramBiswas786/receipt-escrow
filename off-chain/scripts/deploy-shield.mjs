import { randomBytes } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { keccak_256 } from "@noble/hashes/sha3";
import { bytesToHex } from "@noble/hashes/utils";
import {
  KoiosProvider,
  MeshTxBuilder,
  MeshWallet,
  mConStr0,
  resolvePaymentKeyHash,
  resolvePlutusScriptAddress,
  resolveScriptHash,
} from "@meshsdk/core";

const words = JSON.parse(readFileSync("/tmp/receipt-secrets/wallet.json", "utf8")).words;
const provider = new KoiosProvider("preprod");
const wallet = new MeshWallet({
  networkId: 0,
  fetcher: provider,
  submitter: provider,
  key: { type: "mnemonic", words },
});
const address = await wallet.getChangeAddress();
const paymentHash = resolvePaymentKeyHash(address);
const applied = readFileSync("/tmp/shield-spend.hex", "utf8").trim();
const scriptHash = resolveScriptHash(applied, "V3");
const scriptAddress = resolvePlutusScriptAddress({ code: applied, version: "V3" }, 0);
const preimage = randomBytes(32);
const claimHash = bytesToHex(keccak_256(preimage));
const unlockAfter = Date.now() + 14 * 24 * 60 * 60 * 1000;
const family = "6b65656c";
const datum = mConStr0([family, paymentHash, 1, claimHash, paymentHash, unlockAfter]);
const utxos = await wallet.getUtxos();
const collateral = utxos[0];
const tx = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const unsigned = await tx
  .txOut(scriptAddress, [{ unit: "lovelace", quantity: "10000000" }])
  .txOutInlineDatumValue(datum)
  .txOutReferenceScript(applied, "V3")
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
  family,
  version: 1,
  issuer: paymentHash,
  claimHash,
  unlockAfter,
  lockedLovelace: "10000000",
  txHash,
};
writeFileSync("/tmp/receipt-secrets/shield-lock.json", JSON.stringify({ ...record, preimage: bytesToHex(preimage) }, null, 2), { mode: 0o600 });
console.log(JSON.stringify(record, null, 2));
