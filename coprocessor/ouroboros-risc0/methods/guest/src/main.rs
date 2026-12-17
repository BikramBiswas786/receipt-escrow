use risc0_zkvm::guest::env;
use serde::Deserialize;
use sha3::{Digest, Keccak256};

#[derive(Deserialize)]
struct Block {
    hash: String,
    parent_hash: String,
    block_height: u64,
    abs_slot: u64,
}

#[derive(Deserialize)]
struct Input {
    chain: Vec<Block>,
    tx_hashes: Vec<String>,
    recover: String,
    firewall_hex: String,
    keel_digest_hex: String,
}

fn keccak(bytes: &[u8]) -> [u8; 32] {
    let mut hasher = Keccak256::new();
    hasher.update(bytes);
    hasher.finalize().into()
}

fn midnight_bound(firewall_hex: &str, keel_digest_hex: &str) -> [u8; 32] {
    let mut padded = firewall_hex.to_string();
    while padded.len() < 64 {
        padded.push('0');
    }
    let mut msg = hex::decode(&padded).expect("firewall hex");
    msg.extend(hex::decode(keel_digest_hex).expect("keel hex"));
    keccak(&msg)
}

fn main() {
    let input: Input = env::read();
    if input.chain.len() < 2 {
        panic!("need at least two blocks");
    }
    for pair in input.chain.windows(2) {
        if pair[0].parent_hash != pair[1].hash {
            panic!("parent break");
        }
        if pair[0].block_height != pair[1].block_height + 1 {
            panic!("height break");
        }
        if pair[0].abs_slot <= pair[1].abs_slot {
            panic!("slot break");
        }
    }
    if !input.tx_hashes.iter().any(|tx| tx == &input.recover) {
        panic!("recover tx missing");
    }
    let bound = midnight_bound(&input.firewall_hex, &input.keel_digest_hex);
    let tip = hex::decode(&input.chain[0].hash).expect("tip hex");
    if tip.len() != 32 {
        panic!("tip len");
    }
    let mut msg = [0u8; 64];
    msg[..32].copy_from_slice(&bound);
    msg[32..].copy_from_slice(&tip);
    // This journal is keccak256(midnightBound || tip). It does not cover a VRF or KES proof.
    env::commit_slice(&keccak(&msg));
}
