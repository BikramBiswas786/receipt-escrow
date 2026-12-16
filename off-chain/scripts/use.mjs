#!/usr/bin/env node
/**
 * Usable dead-man path.
 *
 *   node scripts/use.mjs status
 *   node scripts/use.mjs open
 *
 * status reads the public preprod vaults. It prints no key.
 * open locks 21 tADA on the firewall, already silent, then recovers it
 * with one Winternitz leaf. The key stays in /tmp/receipt-secrets.
 */
import { chmodSync, readFileSync, writeFileSync } from "node:fs";
import { blake2b } from "@noble/hashes/blake2b";
import { keccak_256 } from "@noble/hashes/sha3";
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
import { createVaultKeys, signDigest } from "./firewall-lib.mjs";

const cfg = SLOT_CONFIG_NETWORK.preprod;
const firewallHash = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
const firewallAddress = scriptHashToBech32(firewallHash, undefined, 0);
const published = [
  {
    id: "hold-30-dec",
    tx: "fb01766b846be849b31e2961eed63fdd2c40dc70f1c8ae9b6d98a111ffa74411",
    silentAt: 1798613077000,
    lovelace: 21_000_000,
  },
  {
    id: "original-27-dec",
    tx: "7a0a1ac5b23326eb7c636d195330fb425fbb831a864baba7ffa01c943b1d7879",
    silentAt: 1798406594000,
    lovelace: 25_000_000,
    script: "769370327a836966d009394371d349968b51dd49df93cd9868e6b4f4",
  },
];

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
function recoverDigest(vkey, lovelace, start, index) {
  return bytesToHex(
    blake2b(
      concat(Uint8Array.of(0x00, 0x00, 0x00), hexToBytes(vkey), u8be(lovelace, 8), u8be(start, 8), u8be(index, 1)),
      { dkLen: 32 },
    ),
  );
}
function midnightBound(digestHex) {
  const vault = hexToBytes(firewallHash.padEnd(64, "0").slice(0, 64));
  return bytesToHex(keccak_256(concat(vault, hexToBytes(digestHex))));
}
async function waitTx(hash) {
  for (let i = 0; i < 40; i++) {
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
async function utxosAt(address) {
  const res = await fetch("https://preprod.koios.rest/api/v1/address_utxos", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ _addresses: [address] }),
  });
  return res.json();
}

const [cmd] = process.argv.slice(2);

if (cmd === "status") {
  const rows = await utxosAt(firewallAddress);
  const now = Date.now();
  console.log(
    JSON.stringify(
      {
        now,
        firewall: firewallHash,
        address: firewallAddress,
        outputs: rows.map((row) => ({ tx: row.tx_hash, lovelace: row.value })),
        published: published.map((row) => ({
          ...row,
          state: now >= row.silentAt ? "silent" : "alive",
          silentAt: new Date(row.silentAt).toISOString(),
        })),
        use: "node scripts/use.mjs open   # locks 21 tADA already silent, then recovers it with one hash leaf",
      },
      null,
      2,
    ),
  );
} else if (cmd === "open") {
  const words = JSON.parse(readFileSync("/tmp/receipt-secrets/wallet.json", "utf8")).words;
  const provider = new KoiosProvider("preprod");
  const wallet = new MeshWallet({
    networkId: 0,
    fetcher: provider,
    submitter: provider,
    key: { type: "mnemonic", words },
  });
  const blueprint = JSON.parse(readFileSync("/tmp/receipt-escrow/on-chain/plutus.json", "utf8"));
  const firewall = blueprint.validators.find((v) => v.title === "firewall.firewall.spend");
  if (firewall.hash !== firewallHash) throw new Error("blueprint hash changed");
  const code = firewall.compiledCode;
  const address = await wallet.getChangeAddress();
  const authorizer = resolvePaymentKeyHash(address);
  const keys = createVaultKeys(8);
  const salt = randomBytes(32);
  const slot = unixTimeToEnclosingSlot(Date.now() - 120_000, cfg);
  const start = slotToBeginUnixTime(slot, cfg);
  const deadline = start - 60_000;
  const silentCommit = seal(deadline, salt);
  const datum = mConStr0([
    "6b65656c",
    1,
    mConStr0([authorizer]),
    silentCommit,
    keys.heartbeat.tip,
    keys.heartbeat.reveals.length,
    keys.root,
    0,
    mConStr0([authorizer]),
    mBool(false),
  ]);
  writeFileSync(
    "/tmp/receipt-secrets/use-open.json",
    JSON.stringify({ keys, deadline, salt: bytesToHex(salt) }),
    { mode: 0o600 },
  );
  chmodSync("/tmp/receipt-secrets/use-open.json", 0o600);

  const utxos = await wallet.getUtxos();
  const collateral = utxos.find((u) =>
    u.output.amount.some((a) => a.unit === "lovelace" && BigInt(a.quantity) >= 5_000_000n),
  );
  if (!collateral) throw new Error("no collateral");
  const deploy = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
  const unsigned = await deploy
    .txOut(firewallAddress, [{ unit: "lovelace", quantity: "21000000" }])
    .txOutInlineDatumValue(datum)
    .txOutReferenceScript(code, "V3")
    .changeAddress(address)
    .selectUtxosFrom(utxos)
    .txInCollateral(collateral.input.txHash, collateral.input.outputIndex, collateral.output.amount, collateral.output.address)
    .complete();
  const deployHash = await wallet.submitTx(await wallet.signTx(unsigned));
  console.log(JSON.stringify({ step: "lock", deployHash, silent: true }));
  await waitTx(deployHash);

  const rows = await utxosAt(firewallAddress);
  const probe = rows.find((row) => row.tx_hash === deployHash);
  if (!probe) throw new Error("locked output missing");
  const digest = recoverDigest(authorizer, Number(probe.value), start, 0);
  const signature = signDigest(keys.leaves[0].secrets, digest);
  const walletUtxos = await wallet.getUtxos();
  const collateral2 = walletUtxos.find((u) =>
    u.output.amount.some((a) => a.unit === "lovelace" && BigInt(a.quantity) >= 5_000_000n && BigInt(a.quantity) < 500_000_000n),
  );
  if (!collateral2) throw new Error("no small collateral");
  const open = new MeshTxBuilder({ fetcher: provider, submitter: provider, network: "preprod" });
  const openUnsigned = await open
    .spendingPlutusScriptV3()
    .txIn(probe.tx_hash, Number(probe.tx_index), [{ unit: "lovelace", quantity: probe.value }], firewallAddress)
    .txInScript(code)
    .txInInlineDatumPresent()
    .txInRedeemerValue(
      mConStr2([0, keys.leaves[0].pubkey, signature, keys.proofs[0], deadline, bytesToHex(salt)]),
      "Mesh",
      { mem: 14_000_000, steps: 8_000_000_000 },
    )
    .txOut(address, [{ unit: "lovelace", quantity: probe.value }])
    .invalidBefore(slot)
    .invalidHereafter(unixTimeToEnclosingSlot(Date.now() + 2 * 60 * 60 * 1000, cfg))
    .changeAddress(address)
    .selectUtxosFrom(walletUtxos.filter((u) => u.input.txHash !== collateral2.input.txHash || u.input.outputIndex !== collateral2.input.outputIndex))
    .txInCollateral(collateral2.input.txHash, collateral2.input.outputIndex, collateral2.output.amount, collateral2.output.address)
    .complete();
  const recoverHash = await wallet.submitTx(await wallet.signTx(openUnsigned));
  console.log(JSON.stringify({ step: "recover", recoverHash, keelDigest: digest, midnightBound: midnightBound(digest) }));
  await waitTx(recoverHash);
  const evidence = {
    product: "keel-use-open",
    network: "cardano-preprod",
    whatItIs: "Already-silent vault opened by one blake2b Winternitz leaf. Midnight bind is keccak of the vault id and that digest.",
    lock: deployHash,
    recover: recoverHash,
    keelDigest: digest,
    midnightBound: midnightBound(digest),
    firewall: firewallHash,
    not: ["a bridge", "an on-chain lattice check", "mainnet"],
  };
  writeFileSync("/tmp/receipt-escrow/evidence/usable-open.json", JSON.stringify(evidence, null, 2) + "\n");
  console.log(JSON.stringify({ step: "confirmed", recover: recoverHash }));
} else {
  console.error("usage: node scripts/use.mjs status|open");
  process.exit(1);
}
