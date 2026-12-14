#!/usr/bin/env node
/**
 * Deploys the source firewall on a new preprod UTxO.
 * Does not spend the live 76937032 vault.
 * Writes public evidence only. Secrets stay in /tmp/receipt-secrets.
 */
import { execFileSync } from "node:child_process";
import { chmodSync, readFileSync, writeFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { bytesToHex, hexToBytes, randomBytes } from "@noble/hashes/utils";
import {
  KoiosProvider,
  MeshTxBuilder,
  MeshWallet,
  SLOT_CONFIG_NETWORK,
  mBool,
  mConStr0,
  mConStr2,
  resolvePaymentKeyHash,
  slotToBeginUnixTime,
  unixTimeToEnclosingSlot,
} from "@meshsdk/core";
import { scriptHashToBech32 } from "@meshsdk/core-cst";
import { createVaultKeys, noteUsed, signDigest } from "./firewall-lib.mjs";
import { commit, generate, publicView, sign as mldsaSign } from "./pq.mjs";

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
const AIKEN = "/root/.aiken/versions/v1.1.24/aiken-x86_64-unknown-linux-musl/aiken";
const QVITRN =
  "qvitrn-hybrid-6:58cd0ce8382a5deec409cd81c26ca4162ac7567d0b2fb4dc87ae9e0011c342df";

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
function u8be(value, size) {
  const out = new Uint8Array(size);
  let n = BigInt(value);
  for (let i = size - 1; i >= 0; i--) {
    out[i] = Number(n & 0xffn);
    n >>= 8n;
  }
  return out;
}
function concat(...parts) {
  const len = parts.reduce((sum, part) => sum + part.length, 0);
  const out = new Uint8Array(len);
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}
function seal(deadline, salt) {
  return bytesToHex(blake2b(concat(u8be(deadline, 8), salt), { dkLen: 32 }));
}
function recoverDigestVkey(vkey, lovelace, start, index) {
  return bytesToHex(
    blake2b(
      concat(
        Uint8Array.of(0x00, 0x00, 0x00),
        hexToBytes(vkey),
        u8be(lovelace, 8),
        u8be(start, 8),
        u8be(index, 1),
      ),
      { dkLen: 32 },
    ),
  );
}
function startMs() {
  const slot = unixTimeToEnclosingSlot(Date.now() - 90_000, cfg);
  return { slot, start: slotToBeginUnixTime(slot, cfg) };
}
async function waitTx(hash) {
  for (let i = 0; i < 30; i++) {
    await sleep(8000);
    const res = await fetch("https://preprod.koios.rest/api/v1/tx_status", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ _tx_hashes: [hash] }),
    });
    const body = await res.json();
    if (body?.[0]?.num_confirmations > 0) return body[0].num_confirmations;
  }
  throw new Error(`unconfirmed ${hash}`);
}
function amountOf(row) {
  return [{ unit: "lovelace", quantity: row.value }];
}
function collateralOf(utxos) {
  const pick = utxos.find((utxo) =>
    utxo.output.amount.some((asset) => asset.unit === "lovelace" && BigInt(asset.quantity) >= 5_000_000n),
  );
  if (!pick) throw new Error("no collateral");
  return pick;
}
function datumOf({ tip, root, authorizer, beneficiary, silentCommit, heartbeats }) {
  return mConStr0([
    "6b65656c",
    1,
    mConStr0([authorizer]),
    silentCommit,
    tip,
    heartbeats,
    root,
    0,
    mConStr0([beneficiary]),
    mBool(false),
  ]);
}

execFileSync(AIKEN, ["build"], { cwd: "/tmp/receipt-escrow/on-chain", stdio: "inherit" });
const blueprint = JSON.parse(readFileSync("/tmp/receipt-escrow/on-chain/plutus.json", "utf8"));
const firewall = blueprint.validators.find((v) => v.title === "firewall.firewall.spend");
const continuity = blueprint.validators.find((v) => v.title === "continuity.continuity.spend");
const firewallCode = firewall.compiledCode;
const continuityCode = continuity.compiledCode;
const firewallHash = firewall.hash;
const continuityHash = continuity.hash;
const firewallAddress = scriptHashToBech32(firewallHash, undefined, 0);
const continuityAddress = scriptHashToBech32(continuityHash, undefined, 0);
if (firewallHash === "769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4") {
  throw new Error("refusing to treat the live script as the new one");
}

const address = await wallet.getChangeAddress();
const authorizer = resolvePaymentKeyHash(address);
const keys = createVaultKeys(8);
const mldsa = generate();
const salt = randomBytes(32);
const { slot, start } = startMs();
const deadline = start - 60_000;
const silentCommit = seal(deadline, salt);
const probeAda = 21_000_000;
const probeDatum = datumOf({
  tip: keys.heartbeat.tip,
  root: keys.root,
  authorizer,
  beneficiary: authorizer,
  silentCommit,
  heartbeats: keys.heartbeat.reveals.length,
});

writeFileSync(`${secrets}/firewall-v2-state.json`, JSON.stringify({ keys, deadline, salt: bytesToHex(salt) }), {
  mode: 0o600,
});
chmodSync(`${secrets}/firewall-v2-state.json`, 0o600);

const utxos = await wallet.getUtxos();
const collateral = collateralOf(utxos);
const deploy = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const unsigned = await deploy
  .txOut(firewallAddress, [{ unit: "lovelace", quantity: String(probeAda) }])
  .txOutInlineDatumValue(probeDatum)
  .txOutReferenceScript(firewallCode, "V3")
  .changeAddress(address)
  .selectUtxosFrom(utxos)
  .txInCollateral(
    collateral.input.txHash,
    collateral.input.outputIndex,
    collateral.output.amount,
    collateral.output.address,
  )
  .complete();
const deployHash = await wallet.submitTx(await wallet.signTx(unsigned));
console.log(JSON.stringify({ step: "probe-deploy", deployHash, firewallHash, firewallAddress, start, deadline }));
await waitTx(deployHash);

const rows = await fetch("https://preprod.koios.rest/api/v1/address_utxos", {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({ _addresses: [firewallAddress] }),
}).then((res) => res.json());
const probe = rows.find((row) => row.tx_hash === deployHash);
if (!probe) throw new Error("probe output missing");

const digest = recoverDigestVkey(authorizer, Number(probe.value), start, 0);
const leaf = keys.leaves[0];
const signature = signDigest(leaf.secrets, digest);
const mldsaSig = mldsaSign(hexToBytes(digest), mldsa.secretKey);
const walletUtxos = await wallet.getUtxos();
const collateral2 = collateralOf(walletUtxos);
const open = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const openUnsigned = await open
  .spendingPlutusScriptV3()
  .txIn(probe.tx_hash, Number(probe.tx_index), amountOf(probe), firewallAddress)
  .txInScript(firewallCode)
  .txInInlineDatumPresent()
  .txInRedeemerValue(
    mConStr2([0, leaf.pubkey, signature, keys.proofs[0], deadline, bytesToHex(salt)]),
    "Mesh",
    { mem: 14_000_000, steps: 8_000_000_000 },
  )
  .txOut(address, [{ unit: "lovelace", quantity: probe.value }])
  .invalidBefore(slot)
  .invalidHereafter(unixTimeToEnclosingSlot(Date.now() + 2 * 60 * 60 * 1000, cfg))
  .changeAddress(address)
  .selectUtxosFrom(walletUtxos)
  .txInCollateral(
    collateral2.input.txHash,
    collateral2.input.outputIndex,
    collateral2.output.amount,
    collateral2.output.address,
  )
  .complete();
const recoverHash = await wallet.submitTx(await wallet.signTx(openUnsigned));
noteUsed(keys, "leaf", 0);
console.log(JSON.stringify({ step: "probe-recover", recoverHash, digest }));
await waitTx(recoverHash);

const qvitrnCommit = bytesToHex(blake2b(new TextEncoder().encode(QVITRN), { dkLen: 32 }));
const holdAda = 21_000_000;
const bindAda = 21_000_000;
const holdDeadline = start + 14 * 24 * 60 * 60 * 1000;
const holdSalt = randomBytes(32);
const holdCommit = seal(holdDeadline, holdSalt);
const holdKeys = createVaultKeys(8);
const holdDatum = datumOf({
  tip: holdKeys.heartbeat.tip,
  root: holdKeys.root,
  authorizer,
  beneficiary: authorizer,
  silentCommit: holdCommit,
  heartbeats: holdKeys.heartbeat.reveals.length,
});
const bindDatum = mConStr0(["6b65656c", 1, firewallHash, commit(mldsa.publicKey), qvitrnCommit]);
writeFileSync(
  `${secrets}/firewall-v2-hold.json`,
  JSON.stringify({ keys: holdKeys, deadline: holdDeadline, salt: bytesToHex(holdSalt) }),
  { mode: 0o600 },
);
const utxos3 = await wallet.getUtxos();
const collateral3 = collateralOf(utxos3);
const hold = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
const holdUnsigned = await hold
  .txOut(firewallAddress, [{ unit: "lovelace", quantity: String(holdAda) }])
  .txOutInlineDatumValue(holdDatum)
  .txOutReferenceScript(firewallCode, "V3")
  .txOut(continuityAddress, [{ unit: "lovelace", quantity: String(bindAda) }])
  .txOutInlineDatumValue(bindDatum)
  .txOutReferenceScript(continuityCode, "V3")
  .changeAddress(address)
  .selectUtxosFrom(utxos3)
  .txInCollateral(
    collateral3.input.txHash,
    collateral3.input.outputIndex,
    collateral3.output.amount,
    collateral3.output.address,
  )
  .complete();
const holdHash = await wallet.submitTx(await wallet.signTx(holdUnsigned));
console.log(JSON.stringify({ step: "hold", holdHash, continuityHash, continuityAddress }));
await waitTx(holdHash);

const evidence = {
  product: "Keel firewall v2",
  network: "cardano-preprod",
  branch: "feat/grant-readiness",
  liveVaultUntouched: "769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4",
  firewallHash,
  firewallAddress,
  continuityHash,
  continuityAddress,
  probe: { deploy: deployHash, recover: recoverHash, lovelace: probeAda, leaf: 0 },
  hold: { tx: holdHash, lovelace: holdAda, silence: holdDeadline },
  bind: { lovelace: bindAda, mldsa: publicView(mldsa), qvitrn: QVITRN, qvitrnCommit },
  whatItIs: "Hash-based Winternitz cold path, Ed25519 hot path, ML-DSA-65 off-chain custody, Q-VITRN Preview commitment.",
  whatItIsNot: ["an on-chain ML-DSA verifier", "a quantum-safe ledger", "a Q-VITRN port to Cardano", "the live 25 tADA vault"],
};
writeFileSync("/tmp/receipt-escrow/evidence/firewall-v2-preprod.json", JSON.stringify(evidence, null, 2));
console.log(JSON.stringify({ step: "evidence", firewallHash, recoverHash, holdHash }));
