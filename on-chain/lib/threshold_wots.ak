use aiken/crypto.{blake2b_256}
use aiken/collection/list
use aiken/primitive/bytearray

/// 2-of-3. Officers never share a root seed.
/// group_root is blake2b_256 of the three officer tips in order.
/// A partial is that officer's tip. Two distinct officers are required.
pub fn group_root(a: ByteArray, b: ByteArray, c: ByteArray) -> ByteArray {
  blake2b_256(bytearray.concat(a, bytearray.concat(b, c)))
}

fn tip_of(officers: List<ByteArray>, index: Int) -> ByteArray {
  if index == 0 {
    expect [tip, ..] = officers
    tip
  } else if index == 1 {
    expect [_, tip, ..] = officers
    tip
  } else {
    expect [_, _, tip] = officers
    tip
  }
}

pub fn accepts(
  root: ByteArray,
  officers: List<ByteArray>,
  first: Int,
  first_tip: ByteArray,
  second: Int,
  second_tip: ByteArray,
) -> Bool {
  list.length(officers) == 3
    && root == group_root(
      tip_of(officers, 0),
      tip_of(officers, 1),
      tip_of(officers, 2),
    )
    && first != second
    && first >= 0
    && first < 3
    && second >= 0
    && second < 3
    && first_tip == tip_of(officers, first)
    && second_tip == tip_of(officers, second)
}

test threshold_accepts_two_distinct_officers() {
  let officers = [#"aa", #"bb", #"cc"]
  let root = group_root(#"aa", #"bb", #"cc")
  accepts(root, officers, 0, #"aa", 1, #"bb")
}

test threshold_refuses_one_of_three() fail {
  let officers = [#"aa", #"bb", #"cc"]
  let root = group_root(#"aa", #"bb", #"cc")
  accepts(root, officers, 0, #"aa", 0, #"aa")
}

test threshold_refuses_duplicate_signer() fail {
  let officers = [#"aa", #"bb", #"cc"]
  let root = group_root(#"aa", #"bb", #"cc")
  accepts(root, officers, 1, #"bb", 1, #"bb")
}

test threshold_refuses_cross_digest_splice() fail {
  let officers = [#"aa", #"bb", #"cc"]
  let root = group_root(#"aa", #"bb", #"cc")
  accepts(root, officers, 0, #"aa", 1, #"dd")
}
