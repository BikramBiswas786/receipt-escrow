use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray

/// Sixteen one-time keys under one root. The datum stores the root and a mask.
/// A signature names its leaf. The mask bit for that leaf must be clear, and
/// the next datum sets it. A second use of the same leaf fails.
/// The proof is four siblings, one per level, low bit first.
pub const depth: Int = 4

pub const leaf_count: Int = 16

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

fn parent(left: ByteArray, right: ByteArray) -> ByteArray {
  blake2b_256(bytearray.concat(left, right))
}

pub fn root_of(leaf: ByteArray, index: Int, proof: List<ByteArray>) -> ByteArray {
  when proof is {
    [] -> leaf
    [sibling, ..rest] -> {
      let next =
        if index % 2 == 0 {
          parent(leaf, sibling)
        } else {
          parent(sibling, leaf)
        }
      root_of(next, index / 2, rest)
    }
  }
}

pub fn member(root: ByteArray, leaf: ByteArray, index: Int, proof: List<ByteArray>) -> Bool {
  and {
    index >= 0,
    index < leaf_count,
    list.length(proof) == depth,
    root_of(leaf, index, proof) == root,
  }
}

/// Siblings for leaf 0 when leaves 1..15 are blake2b of that index as one byte.
/// Leaf 0 itself is not in the proof.
pub fn zero_siblings() -> List<ByteArray> {
  let l1 = blake2b_256(bytearray.from_int_big_endian(1, 1))
  let l2 = blake2b_256(bytearray.from_int_big_endian(2, 1))
  let l3 = blake2b_256(bytearray.from_int_big_endian(3, 1))
  let l4 = blake2b_256(bytearray.from_int_big_endian(4, 1))
  let l5 = blake2b_256(bytearray.from_int_big_endian(5, 1))
  let l6 = blake2b_256(bytearray.from_int_big_endian(6, 1))
  let l7 = blake2b_256(bytearray.from_int_big_endian(7, 1))
  let l8 = blake2b_256(bytearray.from_int_big_endian(8, 1))
  let l9 = blake2b_256(bytearray.from_int_big_endian(9, 1))
  let l10 = blake2b_256(bytearray.from_int_big_endian(10, 1))
  let l11 = blake2b_256(bytearray.from_int_big_endian(11, 1))
  let l12 = blake2b_256(bytearray.from_int_big_endian(12, 1))
  let l13 = blake2b_256(bytearray.from_int_big_endian(13, 1))
  let l14 = blake2b_256(bytearray.from_int_big_endian(14, 1))
  let l15 = blake2b_256(bytearray.from_int_big_endian(15, 1))
  let n23 = parent(l2, l3)
  let n45 = parent(l4, l5)
  let n67 = parent(l6, l7)
  let n89 = parent(l8, l9)
  let nab = parent(l10, l11)
  let ncd = parent(l12, l13)
  let nef = parent(l14, l15)
  let upper_left = parent(n45, n67)
  let right = parent(parent(n89, nab), parent(ncd, nef))
  [l1, n23, upper_left, right]
}

test fewtime_bit_roundtrip() {
  bit_on(set_bit(0, 2), 2) && bit_on(set_bit(0, 15), 15) && !bit_on(set_bit(0, 2), 1)
}

test fewtime_accepts_leaf_zero() {
  let leaf = blake2b_256(bytearray.from_int_big_endian(0, 1))
  let proof = zero_siblings()
  member(root_of(leaf, 0, proof), leaf, 0, proof)
}

test fewtime_refuses_swapped_sibling() fail {
  let leaf = blake2b_256(bytearray.from_int_big_endian(0, 1))
  let proof = zero_siblings()
  expect [a, b, c, d] = proof
  member(root_of(leaf, 0, proof), leaf, 0, [b, a, c, d])
}

test fewtime_refuses_a_short_proof() fail {
  let leaf = blake2b_256(bytearray.from_int_big_endian(0, 1))
  expect [a, .._] = zero_siblings()
  member(root_of(leaf, 0, zero_siblings()), leaf, 0, [a])
}
