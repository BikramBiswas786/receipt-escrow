//! Writes the fixture check. This is not a STARK receipt.
use ouroboros_zk_client::verify_preprod_fixture;

fn main() {
    const FIREWALL: &str = "6a952eb45a1c2ed0fccabaf78b1cd9fbbf77f6c07c3cd2101eb3e201";
    const KEEL: &str = "faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f";
    const RECOVER: &str = "02b499a70d0cf236868052aab0477d49c4038c2f920fe10a698b7b94c64b4919";
    let fixture = include_str!("../headers.json");
    let report = verify_preprod_fixture(fixture, RECOVER, FIREWALL, KEEL).expect("fixture");
    let body = format!(
        r#"{{
  "blocks": {blocks},
  "oldest_height": {oldest},
  "tip_height": {tip_h},
  "tip_hash": "{tip}",
  "recover_tx": "{recover}",
  "recover_included": {inc},
  "midnight_bound": "{bound}",
  "journal": "{journal}",
  "linkage": "{linkage}",
  "vrf": "{vrf}",
  "confirmations_at_fetch": 1617,
  "k": 2160,
  "stark": false,
  "sp1": false,
  "risc0": false,
  "not": [
    "a Praos VRF check",
    "a KES check",
    "a trustless light client",
    "a STARK of the header chain"
  ]
}}
"#,
        blocks = report.blocks,
        oldest = report.oldest_height,
        tip_h = report.tip_height,
        tip = report.tip_hash,
        recover = RECOVER,
        inc = report.recover_included,
        bound = report.midnight_bound,
        journal = report.journal,
        linkage = report.linkage,
        vrf = report.vrf,
    );
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../evidence/ouroboros-check.json");
    std::fs::write(&path, body).expect("write");
    println!("wrote {}", path.display());
}
