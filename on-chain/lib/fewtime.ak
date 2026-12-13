use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray

/// Four one-time keys under one root. The datum stores the root and a mask.
/// A signature names its leaf. The mask bit for that leaf must be clear, and
/// the next datum sets it. A second use of the same leaf fails.
pub fn key_id(pubkey: List<ByteArray>) -> ByteArray {
  blake2b_256(list.foldl(pubkey, #"", fn(part, acc) { bytearray.concat(acc, part) }))
}

pub fn pow2(n: Int) -> Int {
  if n <= 0 {
    1
  } else {
    2 * pow2(n - 1)
  }
}

pub fn bit_on(mask: Int, index: Int) -> Bool {
  (mask / pow2(index)) % 2 == 1
}

pub fn set_bit(mask: Int, index: Int) -> Int {
  mask + pow2(index)
}

pub fn root_of(leaf: ByteArray, index: Int, proof: List<ByteArray>) -> ByteArray {
  expect [sibling, uncle] = proof
  let first =
    if index % 2 == 0 {
      blake2b_256(bytearray.concat(leaf, sibling))
    } else {
      blake2b_256(bytearray.concat(sibling, leaf))
    }
  if index / 2 == 0 {
    blake2b_256(bytearray.concat(first, uncle))
  } else {
    blake2b_256(bytearray.concat(uncle, first))
  }
}

pub fn member(root: ByteArray, leaf: ByteArray, index: Int, proof: List<ByteArray>) -> Bool {
  and {
    index >= 0,
    index <= 3,
    list.length(proof) == 2,
    root_of(leaf, index, proof) == root,
  }
}

test fewtime_bit_roundtrip() {
  bit_on(set_bit(0, 2), 2) && !bit_on(set_bit(0, 2), 1)
}

test fewtime_accepts_leaf_zero() {
  let l0 = blake2b_256("l0")
  let l1 = blake2b_256("l1")
  let l2 = blake2b_256("l2")
  let l3 = blake2b_256("l3")
  let left = blake2b_256(bytearray.concat(l0, l1))
  let right = blake2b_256(bytearray.concat(l2, l3))
  let root = blake2b_256(bytearray.concat(left, right))
  member(root, l0, 0, [l1, right])
}

test fewtime_refuses_swapped_sibling() fail {
  let l0 = blake2b_256("l0")
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let left = blake2b_256(bytearray.concat(l0, l1))
  let root = blake2b_256(bytearray.concat(left, right))
  member(root, l0, 0, [l0, right])
}
