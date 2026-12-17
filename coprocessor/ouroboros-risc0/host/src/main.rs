use methods::{HEADER_CHAIN_ELF, HEADER_CHAIN_ID};
use risc0_zkvm::{default_prover, ExecutorEnv};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use std::env;
use std::fs;

#[derive(Deserialize)]
struct Fixture {
    chain: Vec<Block>,
    block_txs: Vec<TxRow>,
}

#[derive(Clone, Deserialize, serde::Serialize)]
struct Block {
    hash: String,
    parent_hash: String,
    block_height: u64,
    abs_slot: u64,
}

#[derive(Deserialize)]
struct TxRow {
    tx_hash: String,
}

#[derive(serde::Serialize)]
struct Input {
    chain: Vec<Block>,
    tx_hashes: Vec<String>,
    recover: String,
    firewall_hex: String,
    keel_digest_hex: String,
}

fn main() {
    if env::args().nth(1).as_deref() == Some("verify") {
        let path = env::args().nth(2).expect("receipt path");
        let bytes = fs::read(&path).expect("read receipt");
        let receipt: risc0_zkvm::Receipt = bincode::deserialize(&bytes).expect("decode receipt");
        receipt.verify(HEADER_CHAIN_ID).expect("verify");
        if receipt.journal.bytes.len() != 32 {
            panic!("journal len");
        }
        println!("{}", hex::encode(&receipt.journal.bytes));
        return;
    }
    let fixture_path = env::args()
        .nth(1)
        .unwrap_or_else(|| "/tmp/receipt-escrow/coprocessor/ouroboros-zk-client/headers.json".into());
    let out_path = env::args()
        .nth(2)
        .unwrap_or_else(|| "/tmp/risc0-journal.json".into());
    let receipt_path = env::args()
        .nth(3)
        .unwrap_or_else(|| "/tmp/risc0-receipt.bin".into());
    let raw = fs::read_to_string(&fixture_path).expect("fixture");
    let fixture: Fixture = serde_json::from_str(&raw).expect("json");
    let input = Input {
        chain: fixture.chain,
        tx_hashes: fixture.block_txs.into_iter().map(|row| row.tx_hash).collect(),
        recover: "02b499a70d0cf236868052aab0477d49c4038c2f920fe10a698b7b94c64b4919".into(),
        firewall_hex: "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201".into(),
        keel_digest_hex: "faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f".into(),
    };
    let po2: u32 = env::var("SEGMENT_PO2").ok().and_then(|v| v.parse().ok()).unwrap_or(16);
    let env = ExecutorEnv::builder()
        .segment_limit_po2(po2)
        .write(&input)
        .unwrap()
        .build()
        .unwrap();
    let prover = default_prover();
    let prove_info = prover.prove(env, HEADER_CHAIN_ELF).expect("prove");
    let receipt = prove_info.receipt;
    let journal = receipt.journal.bytes.clone();
    if journal.len() != 32 {
        panic!("journal len {}", journal.len());
    }
    let expect = hex::decode("f503313edda9a1a55261a4e9df78b859fc2be4c3643ed6a78b731d0c6bd4000e").unwrap();
    if journal.as_slice() != expect.as_slice() {
        panic!("journal mismatch {}", hex::encode(&journal));
    }
    receipt.verify(HEADER_CHAIN_ID).expect("verify");
    let blob = bincode::serialize(&receipt).expect("encode receipt");
    fs::write(&receipt_path, &blob).expect("write receipt");
    let seal_bytes = bincode_like_len(&receipt);
    let mut hasher = Sha256::new();
    hasher.update(&blob);
    let receipt_sha = hex::encode(hasher.finalize());
    let summary = format!(
        "{{\n  \"prover\": \"risc0\",\n  \"r0vm\": \"3.2.0\",\n  \"dev_mode\": \"{}\",\n  \"segment_limit_po2\": {},\n  \"image_id\": \"{}\",\n  \"journal\": \"{}\",\n  \"receipt_file_bytes\": {},\n  \"seal_plus_journal_bytes\": {},\n  \"receipt_sha256\": \"{receipt_sha}\",\n  \"verified\": true,\n  \"statement\": \"Koios parent_hash chain, height and slot steps, recover tx present, journal = keccak256(midnightBound || tip)\",\n  \"not\": [\"Praos VRF\", \"KES\", \"header CBOR\", \"a Compact verification of this receipt\", \"SP1\"]\n}}\n",
        env::var("RISC0_DEV_MODE").unwrap_or_else(|_| "unset".into()),
        po2,
        hex::encode(id_bytes(&HEADER_CHAIN_ID)),
        hex::encode(&journal),
        blob.len(),
        seal_bytes
    );
    fs::write(&out_path, &summary).expect("write");
    println!("{summary}");
}

fn id_bytes(id: &[u32; 8]) -> [u8; 32] {
    let mut bytes = [0u8; 32];
    for (i, word) in id.iter().enumerate() {
        bytes[i * 4..i * 4 + 4].copy_from_slice(&word.to_le_bytes());
    }
    bytes
}

fn bincode_like_len(receipt: &risc0_zkvm::Receipt) -> usize {
    // The seal is the proof object. Count the bytes we can see without a serde dump.
    receipt.journal.bytes.len()
        + receipt
            .inner
            .composite()
            .map(|c| c.segments.iter().map(|s| s.seal.len()).sum())
            .unwrap_or(0)
}
