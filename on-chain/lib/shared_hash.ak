use aiken/crypto.{blake2b_256, keccak_256, sha2_256}

/// One digest, three builtins. Cardano has all three.
/// Midnight has keccak256 and SHA-256. It has no blake2b.
/// A hybrid still has to run every hash it contains, so it does not
/// remove a missing builtin.

fn chain(bytes: ByteArray, n: Int, kind: Int) -> ByteArray {
  if n <= 0 {
    bytes
  } else if kind == 0 {
    chain(blake2b_256(bytes), n - 1, kind)
  } else if kind == 1 {
    chain(keccak_256(bytes), n - 1, kind)
  } else {
    chain(sha2_256(bytes), n - 1, kind)
  }
}

test shared_blake2b_abc() {
  blake2b_256("abc") == #"bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319"
}

test shared_keccak_abc() {
  keccak_256("abc") == #"4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45"
}

test shared_sha2_abc() {
  sha2_256("abc") == #"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
}

test shared_three_digests_differ() {
  let b = blake2b_256("abc")
  let k = keccak_256("abc")
  let s = sha2_256("abc")
  b != k && k != s && b != s
}

test shared_fifteen_keccak_steps() {
  chain("abc", 15, 1) != keccak_256("abc")
}

test shared_fifteen_sha2_steps() {
  chain("abc", 15, 2) != sha2_256("abc")
}
