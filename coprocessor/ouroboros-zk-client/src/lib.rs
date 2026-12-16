//! Header-chain checker for the Keel recovery block.
//!
//! What this proves on the fixture: eight consecutive Preprod blocks returned by
//! Koios link by `parent_hash`, heights step by one, slots increase toward the
//! tip, and the recovery transaction is in that tip's transaction list.
//!
//! What this does not prove: a Praos VRF or KES signature. Koios does not return
//! the header CBOR, the VRF proof, or the KES signature. A raw header hash is
//! checked only for bodies this crate hashes itself with BLAKE2b-256.
//! No STARK is sealed here. The journal below is what `qvitrn-zk-bridge` checks.

use blake2::digest::consts::U32;
use blake2::digest::Digest;
use blake2::Blake2b;
use serde::Deserialize;
use sha3::Keccak256;

pub type Blake2b256 = Blake2b<U32>;

pub fn blake2b_256(bytes: &[u8]) -> [u8; 32] {
    let mut hasher = Blake2b256::new();
    hasher.update(bytes);
    hasher.finalize().into()
}

pub fn keccak256(bytes: &[u8]) -> [u8; 32] {
    let mut hasher = Keccak256::new();
    hasher.update(bytes);
    hasher.finalize().into()
}

/// `midnightBound = keccak256(hex(firewall).padEnd(64, "0") || keelDigest)`.
/// This matches `off-chain/scripts/bridge-intent.mjs`.
pub fn midnight_bound(firewall_hex: &str, keel_digest_hex: &str) -> [u8; 32] {
    let mut padded = firewall_hex.to_string();
    while padded.len() < 64 {
        padded.push('0');
    }
    let vault = hex::decode(&padded).expect("firewall hex");
    let digest = hex::decode(keel_digest_hex).expect("digest hex");
    let mut msg = vault;
    msg.extend_from_slice(&digest);
    keccak256(&msg)
}

/// Same bytes `qvitrn-zk-bridge.compact` hashes: `keccak256(bound || blockHash)`.
pub fn journal(bound: &[u8; 32], block_hash: &[u8; 32]) -> [u8; 32] {
    let mut msg = [0u8; 64];
    msg[..32].copy_from_slice(bound);
    msg[32..].copy_from_slice(block_hash);
    keccak256(&msg)
}

/// Cardano's header hash is BLAKE2b-256 of the header body.
pub fn header_hash(body: &[u8]) -> [u8; 32] {
    blake2b_256(body)
}

/// `headers[i + 1]` begins with `blake2b_256(headers[i])`.
pub fn verify_hash_chain(headers: &[Vec<u8>]) -> bool {
    if headers.len() < 2 {
        return false;
    }
    headers.windows(2).all(|pair| {
        pair[1].len() >= 32 && pair[1][..32] == header_hash(&pair[0])
    })
}

/// Koios does not serve the 80-byte Praos VRF proof. Refuse a short one.
pub fn vrf_proof_len_ok(proof: &[u8]) -> bool {
    proof.len() == 80
}

#[derive(Debug, Deserialize)]
struct Fixture {
    chain: Vec<Block>,
    block_txs: Vec<TxRow>,
}

#[derive(Debug, Deserialize)]
struct Block {
    hash: String,
    parent_hash: String,
    block_height: u64,
    abs_slot: u64,
}

#[derive(Debug, Deserialize)]
struct TxRow {
    tx_hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChainReport {
    pub blocks: usize,
    pub oldest_height: u64,
    pub tip_height: u64,
    pub tip_hash: String,
    pub recover_included: bool,
    pub midnight_bound: String,
    pub journal: String,
    pub linkage: &'static str,
    pub vrf: &'static str,
}

pub fn verify_preprod_fixture(
    fixture: &str,
    recover_tx: &str,
    firewall_hex: &str,
    keel_digest_hex: &str,
) -> Result<ChainReport, String> {
    let parsed: Fixture = serde_json::from_str(fixture).map_err(|err| err.to_string())?;
    if parsed.chain.len() < 2 {
        return Err("need at least two blocks".into());
    }
    for pair in parsed.chain.windows(2) {
        if pair[0].parent_hash != pair[1].hash {
            return Err(format!(
                "parent break at {} -> {}",
                pair[0].hash, pair[1].hash
            ));
        }
        if pair[0].block_height != pair[1].block_height + 1 {
            return Err("height break".into());
        }
        if pair[0].abs_slot <= pair[1].abs_slot {
            return Err("slot did not increase".into());
        }
    }
    let recover_included = parsed.block_txs.iter().any(|row| row.tx_hash == recover_tx);
    let bound = midnight_bound(firewall_hex, keel_digest_hex);
    let tip = hex::decode(&parsed.chain[0].hash).map_err(|err| err.to_string())?;
    if tip.len() != 32 {
        return Err("tip hash len".into());
    }
    let mut tip32 = [0u8; 32];
    tip32.copy_from_slice(&tip);
    let journal = journal(&bound, &tip32);
    Ok(ChainReport {
        blocks: parsed.chain.len(),
        oldest_height: parsed.chain.last().unwrap().block_height,
        tip_height: parsed.chain[0].block_height,
        tip_hash: parsed.chain[0].hash.clone(),
        recover_included,
        midnight_bound: hex::encode(bound),
        journal: hex::encode(journal),
        linkage: "koios parent_hash chain; header CBOR was not in the payload",
        vrf: "not checked; Koios block_info has no VRF proof bytes",
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    const FIREWALL: &str = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
    const KEEL: &str = "faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f";
    const BOUND: &str = "08a36527c0e57804c42e126e2a9bffddb0379e0058898277e8bf3bd99d400fe4";
    const RECOVER: &str = "02b499a70d0cf236868052aab0477d49c4038c2f920fe10a698b7b94c64b4919";

    #[test]
    fn midnight_bound_matches_the_live_leaf() {
        let got = hex::encode(midnight_bound(FIREWALL, KEEL));
        assert_eq!(got, BOUND);
    }

    #[test]
    fn blake2b_chain_accepts_and_a_break_is_refused() {
        let first = b"header-body-0".to_vec();
        let hash = header_hash(&first);
        let mut second = hash.to_vec();
        second.extend_from_slice(b"-rest");
        assert!(verify_hash_chain(&[first.clone(), second.clone()]));
        let mut broken = second;
        broken[0] ^= 0xff;
        assert!(!verify_hash_chain(&[first, broken]));
    }

    #[test]
    fn short_vrf_proof_is_refused() {
        assert!(!vrf_proof_len_ok(&[0u8; 32]));
        assert!(vrf_proof_len_ok(&[0u8; 80]));
    }

    #[test]
    fn preprod_fixture_links_and_includes_the_recovery() {
        let fixture = include_str!("../headers.json");
        let report = verify_preprod_fixture(fixture, RECOVER, FIREWALL, KEEL).unwrap();
        assert_eq!(report.blocks, 8);
        assert_eq!(report.tip_height, 5535995);
        assert_eq!(report.oldest_height, 5535988);
        assert!(report.recover_included);
        assert_eq!(report.midnight_bound, BOUND);
        assert_eq!(report.journal.len(), 64);
        assert_eq!(
            report.vrf,
            "not checked; Koios block_info has no VRF proof bytes"
        );
    }
}
