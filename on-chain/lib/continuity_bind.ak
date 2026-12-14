use aiken/crypto.{blake2b_256}

/// Hash binding for the companion lock. The validator lives in validators/.
pub fn binds(commit: ByteArray, reveal: ByteArray) -> Bool {
  blake2b_256(reveal) == commit
}

test continuity_binds_the_reveal() {
  let reveal = #"00"
  binds(blake2b_256(reveal), reveal)
}

test continuity_refuses_a_different_reveal() {
  !binds(blake2b_256(#"00"), #"01")
}
