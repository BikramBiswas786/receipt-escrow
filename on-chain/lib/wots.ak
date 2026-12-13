use aiken/collection/list
use aiken/crypto.{keccak_256}

/// Winternitz one-time signature, w = 16.
/// Message is one byte. Two 4-bit digits plus a two-digit checksum give four chains.
/// Each chain end in the public key is keccak_256 applied 16 times to a secret.
/// A signature reveals the intermediate value for each digit. Verification hashes
/// the rest of the way and compares. Reusing a signature is unsafe; this is one-time.
pub const w: Int = 16

pub const chains: Int = 4

pub fn hash_n(bytes: ByteArray, n: Int) -> ByteArray {
  if n <= 0 {
    bytes
  } else {
    hash_n(keccak_256(bytes), n - 1)
  }
}

fn digit(message: Int, index: Int) -> Int {
  if index == 0 {
    message / 16
  } else {
    message % 16
  }
}

fn checksum(message: Int) -> Int {
  (w - 1 - digit(message, 0)) + (w - 1 - digit(message, 1))
}

fn expected_digit(message: Int, index: Int) -> Int {
  let c = checksum(message)
  if index == 0 {
    digit(message, 0)
  } else if index == 1 {
    digit(message, 1)
  } else if index == 2 {
    c / 16
  } else {
    c % 16
  }
}

pub fn verify(pubkey: List<ByteArray>, signature: List<ByteArray>, message: Int) -> Bool {
  if list.length(pubkey) != chains || list.length(signature) != chains {
    False
  } else if message < 0 || message > 255 {
    False
  } else {
    check_chains(pubkey, signature, message, 0)
  }
}

fn check_chains(
  pubkey: List<ByteArray>,
  signature: List<ByteArray>,
  message: Int,
  index: Int,
) -> Bool {
  if index == chains {
    True
  } else {
    expect Some(pk) = list.at(pubkey, index)
    expect Some(sig) = list.at(signature, index)
    let d = expected_digit(message, index)
    let steps = w - 1 - d
    and {
      hash_n(sig, steps) == pk,
      check_chains(pubkey, signature, message, index + 1),
    }
  }
}

const secret_0: ByteArray = "wots-secret-0-keel-demo-32b!!"
const secret_1: ByteArray = "wots-secret-1-keel-demo-32b!!"
const secret_2: ByteArray = "wots-secret-2-keel-demo-32b!!"
const secret_3: ByteArray = "wots-secret-3-keel-demo-32b!!"

fn demo_pk() -> List<ByteArray> {
  [
    hash_n(secret_0, w - 1),
    hash_n(secret_1, w - 1),
    hash_n(secret_2, w - 1),
    hash_n(secret_3, w - 1),
  ]
}

fn demo_sig(message: Int) -> List<ByteArray> {
  [
    hash_n(secret_0, expected_digit(message, 0)),
    hash_n(secret_1, expected_digit(message, 1)),
    hash_n(secret_2, expected_digit(message, 2)),
    hash_n(secret_3, expected_digit(message, 3)),
  ]
}

test wots_accepts_valid_signature() {
  verify(demo_pk(), demo_sig(0xA5), 0xA5)
}

test wots_refuses_wrong_message() fail {
  verify(demo_pk(), demo_sig(0xA5), 0x5A)
}

test wots_refuses_short_signature() fail {
  verify(demo_pk(), [secret_0], 0xA5)
}

test wots_refuses_tampered_signature() fail {
  let sig = demo_sig(0x11)
  expect [a, b, c, _] = sig
  verify(demo_pk(), [a, b, c, secret_0], 0x11)
}
