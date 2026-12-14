use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/interval.{Finite, Interval, IntervalBound, PositiveInfinity}
use aiken/primitive/bytearray
use cardano/address.{Credential, Script, VerificationKey, from_script, from_verification_key}
use cardano/assets.{Assets, difference, from_lovelace, is_zero, lovelace_of, zero}
use cardano/transaction.{
  InlineDatum, Input, NoDatum, Output, OutputReference, Transaction, find_input,
  placeholder,
}
use contracts_library/authorization.{is_authorized}
use fewtime.{bit_on, key_id, member, set_bit}
use wots256.{demo_pubkey, verify}

/// A treasury firewall. Primary signers can withdraw only while they are
/// still checking in. Each check-in reveals the next hash in a chain and
/// pushes the silence deadline forward, at most 90 days at a time. After
/// silence, a one-time key from a four-leaf set can drain the vault or re-arm
/// it. That key signs a 32-byte digest of the action, not a free byte.
/// Ninety days, in POSIX milliseconds.
pub const window_ms: Int = 7_776_000_000

pub type Firewall {
  family: ByteArray,
  version: Int,
  authorizer: Credential,
  silent_after: Int,
  heartbeat_tip: ByteArray,
  heartbeats_left: Int,
  recovery_root: ByteArray,
  used_mask: Int,
  beneficiary: Credential,
  require_script: Bool,
}

pub type Action {
  Heartbeat { reveal: ByteArray, next_deadline: Int }
  Withdraw
  Recover {
    index: Int,
    pubkey: List<ByteArray>,
    signature: List<ByteArray>,
    proof: List<ByteArray>,
  }
  Reset {
    index: Int,
    pubkey: List<ByteArray>,
    signature: List<ByteArray>,
    proof: List<ByteArray>,
    next_tip: ByteArray,
    next_deadline: Int,
    heartbeats: Int,
  }
}

validator firewall {
  spend(
    datum: Option<Firewall>,
    redeemer: Action,
    own_ref: OutputReference,
    tx: Transaction,
  ) {
    expect Some(lock) = datum
    let Transaction { validity_range, extra_signatories, withdrawals, mint, .. } =
      tx
    expect IntervalBound { bound_type: Finite(start), .. } = validity_range.lower_bound
    expect Some(own) = find_input(tx.inputs, own_ref)
    expect Script(own_hash) = own.output.address.payment_credential
    // "Before the deadline" can only be proved by the UPPER bound. The lower
    // bound is chosen by the spender and may be backdated, so it proves
    // nothing about the real time. A transaction with no finite upper bound is
    // valid forever, including after the deadline, so it is never "alive".
    let alive =
      when validity_range.upper_bound.bound_type is {
        Finite(end) -> end <= lock.silent_after
        _ -> False
      }
    let quiet = start >= lock.silent_after
    let profile = lock.family != #"" && lock.version >= 1
    let clean = is_zero(mint)
    when redeemer is {
      Heartbeat { reveal, next_deadline } ->
        and {
          profile,
          clean,
          alive,
          lock.heartbeats_left > 0,
          blake2b_256(reveal) == lock.heartbeat_tip,
          next_deadline > start,
          next_deadline > lock.silent_after,
          next_deadline <= start + window_ms,
          continued(
            tx,
            Script(own_hash),
            own.output.value,
            Firewall {
              ..lock,
              heartbeat_tip: reveal,
              heartbeats_left: lock.heartbeats_left - 1,
              silent_after: next_deadline,
            },
          ),
        }
      Withdraw ->
        and {
          profile,
          clean,
          alive,
          destination_ok(lock),
          is_authorized(lock.authorizer, extra_signatories, withdrawals),
          paid_exact(tx, lock.beneficiary, own.output.value),
        }
      Recover { index, pubkey, signature, proof } ->
        and {
          profile,
          clean,
          quiet,
          destination_ok(lock),
          leaf_ok(lock, index, pubkey, proof),
          verify(
            pubkey,
            signature,
            recover_digest(lock.beneficiary, lovelace_of(own.output.value), start, index),
          ),
          paid_exact(tx, lock.beneficiary, own.output.value),
        }
      Reset {
        index,
        pubkey,
        signature,
        proof,
        next_tip,
        next_deadline,
        heartbeats,
      } ->
        and {
          profile,
          clean,
          quiet,
          leaf_ok(lock, index, pubkey, proof),
          heartbeats >= 1,
          heartbeats <= 64,
          bytearray.length(next_tip) == 32,
          next_deadline > start,
          next_deadline <= start + window_ms,
          verify(
            pubkey,
            signature,
            reset_digest(
              lock.beneficiary,
              lovelace_of(own.output.value),
              start,
              index,
              next_tip,
              next_deadline,
              heartbeats,
            ),
          ),
          continued(
            tx,
            Script(own_hash),
            own.output.value,
            Firewall {
              ..lock,
              silent_after: next_deadline,
              heartbeat_tip: next_tip,
              heartbeats_left: heartbeats,
              used_mask: set_bit(lock.used_mask, index),
            },
          ),
        }
    }
  }

  else(_) {
    fail
  }
}

fn destination_ok(lock: Firewall) -> Bool {
  when lock.beneficiary is {
    Script(_) -> lock.require_script
    VerificationKey(_) -> !lock.require_script
  }
}

fn leaf_ok(lock: Firewall, index: Int, pubkey: List<ByteArray>, proof: List<ByteArray>) -> Bool {
  and {
    !bit_on(lock.used_mask, index),
    member(lock.recovery_root, key_id(pubkey), index, proof),
  }
}

pub fn recover_digest(
  beneficiary: Credential,
  lovelace: Int,
  start: Int,
  index: Int,
) -> ByteArray {
  blake2b_256(
    bytearray.concat(
      #"00",
      bytearray.concat(
        cred_bytes(beneficiary),
        bytearray.concat(
          bytearray.from_int_big_endian(lovelace, 8),
          bytearray.concat(
            bytearray.from_int_big_endian(start, 8),
            bytearray.from_int_big_endian(index, 1),
          ),
        ),
      ),
    ),
  )
}

pub fn reset_digest(
  beneficiary: Credential,
  lovelace: Int,
  start: Int,
  index: Int,
  next_tip: ByteArray,
  next_deadline: Int,
  heartbeats: Int,
) -> ByteArray {
  blake2b_256(
    bytearray.concat(
      #"01",
      bytearray.concat(
        cred_bytes(beneficiary),
        bytearray.concat(
          bytearray.from_int_big_endian(lovelace, 8),
          bytearray.concat(
            bytearray.from_int_big_endian(start, 8),
            bytearray.concat(
              bytearray.from_int_big_endian(index, 1),
              bytearray.concat(
                next_tip,
                bytearray.concat(
                  bytearray.from_int_big_endian(next_deadline, 8),
                  bytearray.from_int_big_endian(heartbeats, 1),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  )
}

fn cred_bytes(credential: Credential) -> ByteArray {
  when credential is {
    VerificationKey(hash) -> bytearray.concat(#"00", hash)
    Script(hash) -> bytearray.concat(#"01", hash)
  }
}

fn continued(tx: Transaction, cred: Credential, needed: Assets, expected: Firewall) -> Bool {
  list.any(
    tx.outputs,
    fn(output) {
      and {
        output.address.payment_credential == cred,
        same(output.value, needed),
        carries(output, expected),
      }
    },
  )
}

fn paid_exact(tx: Transaction, beneficiary: Credential, needed: Assets) -> Bool {
  list.any(
    tx.outputs,
    fn(output) {
      and {
        output.address.payment_credential == beneficiary,
        same(output.value, needed),
      }
    },
  )
}

fn same(left: Assets, right: Assets) -> Bool {
  is_zero(difference(left, right)) && is_zero(difference(right, left))
}

fn carries(output: Output, expected: Firewall) -> Bool {
  when output.datum is {
    InlineDatum(data) -> {
      expect got: Firewall = data
      got == expected
    }
    _ -> False
  }
}

const own_script: ByteArray =
  #"11111111111111111111111111111111111111111111111111111111"

const ben_script: ByteArray =
  #"dddddddddddddddddddddddddddddddddddddddddddddddddddddddd"

const signer: ByteArray =
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

const other: ByteArray =
  #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

fn own_ref() -> OutputReference {
  OutputReference {
    transaction_id: #"0000000000000000000000000000000000000000000000000000000000000000",
    output_index: 0,
  }
}

fn input_of(n: Int) -> Input {
  Input {
    output_reference: own_ref(),
    output: Output {
      address: from_script(own_script),
      value: from_lovelace(n),
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn at(start: Int, signers: List<ByteArray>, outputs: List<Output>, n: Int) -> Transaction {
  Transaction {
    ..at_open(start, signers, outputs, n),
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: Finite(start + 1), is_inclusive: False },
    },
  }
}

fn at_open(start: Int, signers: List<ByteArray>, outputs: List<Output>, n: Int) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [input_of(n)],
    outputs,
    mint: zero,
    validity_range: Interval {
      lower_bound: IntervalBound { bound_type: Finite(start), is_inclusive: True },
      upper_bound: IntervalBound { bound_type: PositiveInfinity, is_inclusive: False },
    },
    extra_signatories: signers,
  }
}

fn pay_script(hash: ByteArray, n: Int, datum: Firewall) -> Output {
  Output {
    address: from_script(hash),
    value: from_lovelace(n),
    datum: InlineDatum(datum),
    reference_script: None,
  }
}

fn pay_script_bare(hash: ByteArray, n: Int) -> Output {
  Output {
    address: from_script(hash),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn pay_key(hash: ByteArray, n: Int) -> Output {
  Output {
    address: from_verification_key(hash),
    value: from_lovelace(n),
    datum: NoDatum,
    reference_script: None,
  }
}

fn sample() -> Firewall {
  Firewall {
    family: #"6b65656c",
    version: 1,
    authorizer: VerificationKey(signer),
    silent_after: 5_000,
    heartbeat_tip: blake2b_256("alive"),
    heartbeats_left: 2,
    recovery_root: #"00",
    used_mask: 0,
    beneficiary: Script(ben_script),
    require_script: True,
  }
}

fn run(lock: Firewall, action: Action, tx: Transaction) {
  firewall.spend(Some(lock), action, own_ref(), tx)
}

test firewall_heartbeat_extends_the_deadline() {
  let lock = sample()
  let next =
    Firewall {
      ..lock,
      heartbeat_tip: "alive",
      heartbeats_left: 1,
      silent_after: 9_000,
    }
  run(
    lock,
    Heartbeat { reveal: "alive", next_deadline: 9_000 },
    at(1_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000),
  )
}

test firewall_refuses_a_late_heartbeat() fail {
  let lock = sample()
  run(
    lock,
    Heartbeat { reveal: "alive", next_deadline: 9_000 },
    at(5_000, [], [], 5_000_000),
  )
}

test firewall_refuses_a_heartbeat_past_the_window() fail {
  let lock = sample()
  run(
    lock,
    Heartbeat { reveal: "alive", next_deadline: 1_000 + window_ms + 1 },
    at(1_000, [], [], 5_000_000),
  )
}

test firewall_refuses_a_wrong_heartbeat() fail {
  run(
    sample(),
    Heartbeat { reveal: "dead", next_deadline: 9_000 },
    at(1_000, [], [], 5_000_000),
  )
}

test firewall_withdraws_while_the_signers_are_alive() {
  run(
    sample(),
    Withdraw,
    at(1_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_withdraw_after_silence() fail {
  run(
    sample(),
    Withdraw,
    at(5_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_withdraw_to_the_wrong_script() fail {
  run(
    sample(),
    Withdraw,
    at(1_000, [signer], [pay_script_bare(other, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_withdraw_onto_a_classical_key() fail {
  run(
    sample(),
    Withdraw,
    at(1_000, [signer], [pay_key(signer, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_an_unsigned_withdraw() fail {
  run(
    sample(),
    Withdraw,
    at(1_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

pub const recover_signature: List<ByteArray> = [
  #"0e8d70e057c0153178e00f70849be1a5f19ff59ae48de0e86b41f37706c68725",
  #"3dbce8c4481e30f36ca3f5aea6ba75b112a8f1b986efad46febe6da16aca74e8",
  #"a5e9f465569f7357269c6666b23983f3b6163e3243a6233ca17a97f43099ce16",
  #"59f73bcd8ab973e37d49e57bbadf13a08fe68669e805cf4ad59fd370b2eb41ac",
  #"dfca810ba4b69a0d55e600ba3ef882a16deb38d75d7a86e2ad84d77b6cb93b71",
  #"d5a6d228fa4b0f926bda87990ba1fa737bc656b415179a9bfb3599ada0aa33c4",
  #"266710620bdb890daffcfc0d7e1cf40a0db689bde3c3565fed0c4eb87b145465",
  #"a7ef1d3196da54f5b9b93c4ac974c1e5ebd8c6cf3a885a334e983bf572e29d2c",
  #"ee013c5056ec7e686e65e8f451986e9473a4e9ac91a7dd8577b4e7cbc023403a",
  #"bb7556c3cf6b8b24450503418a04b93fa3ea4d1ffeded13ac040038effff985b",
  #"f6d3738aeb8298ee2d0852f260d676256479921a72383c649c88395ccf323ecf",
  #"b1ab41f4de75d484f8f1081abbe106ec3dc33cda22bb7bde424edc22975674bf",
  #"af5d2f5bc27e35b0120e577c294c18aef52b03bb76330d261fd5efc9c9a0952c",
  #"5c7f18bbb70deacc5724920e7743b4219151cefcd1929a8bf55fa0f0615829cf",
  #"0db2700b738fb44aa6d5fe3d15497b2bd3d252f3e573df4627dd16b75275faa3",
  #"9765ad6c65597e55dcb9399300a96d82b5e8cbaeb3025443bf306b9afbdd49af",
  #"d0ee0b04796b7f6667d77a906635e743569ad0f9b78ae763050714aa90116f06",
  #"aade690b798c897f162a20ea9ec843d9c9b7f2d16fe378ee97e15a5774df35f6",
  #"c00d121688f5779a4575cb87dee4a4514e4f00b55d896173d9fb54e4e7b5f6ef",
  #"827c436a8ba9f552bb3684c3eb714910c6a5aa952075b2c61a5e596f8cb50020",
  #"8488af9f7e20eba30a738209a79fc3c44a42f3575203b0cc2aa7a5e91d980082",
  #"2b83b7185698aad6c06e2b4fa3a5427db5793d6187642a2e250dfd386fea888e",
  #"5d2aa0a4fe450b5b810e0dabbcabfe9f9fd8d356731b7cfaaace79cd6c92e219",
  #"8f9f0955f0aae2fb3707028eca0bab567e3086a6eae813b2e28478bf2e0d4adb",
  #"2150fedd07d6826a498a7df72959a8b0bf31affeb5d4100d461455bd81636927",
  #"8ba898e977af4eb5008981a4957061c933df4285ba558aca99410fff89d69fd4",
  #"bfcd77b299bf2c5eaf687b282ab930a0977b638a3ea35f0f5db67e8fc7a60242",
  #"d21c67525f21b0b1b5d1af2f6f3ebcc8105d40574994bf0e9bce7bbedf53461c",
  #"88d84fab8034ec30d5aa4396b3ef6accdabb3e569093d5f655629cfea1481748",
  #"5a17c2dd3660ba5eb7992c9cc9115123fe325cca15322ebc346d779e1a823443",
  #"2f619988982e222c42490fb24668b72e99be452c6e2a57fa28670dda699cd4f3",
  #"1f4db44b6707e610b19f3dc1c78800b7c4e484a95e2c9f35e9d3ad8fa697d68a",
  #"693e49bbcc9451399713171c09c71e9f04dae0bdcb674799377699514717ff64",
  #"de1123e5d0dc7a7b3b2a5897ea2b51e27a6eb134610bb778861813fdaf576903",
  #"51cf16a27a448936a51fe51a8f4f9593f74fbf55828b91a015265f10a5da7814",
  #"d87f9c3ba17007148452cadcb2b54fd8c07f9fb48405f9ed5b3e92574c669f90",
  #"98308dff64827fc5e6c9fa055817959408c1e931927b850f1ee43fb427a7aaed",
  #"aeb10649aa95778cb6a62e5e117b6deb5e643c018722a762507e828dc5835d90",
  #"0fd1b20c41ee4525ef74ae895fe933cf47f7d8dc3398483d777f4f80ce297a0e",
  #"79e5e8c3164d8061a6f58b957879682daee00f1833467876129368420aa4fe53",
  #"033af721097c8df561ea30679978acdbb25120dc3e2752d3f26e78629c34bcd9",
  #"75c13c00c883138d78775b537ea13ccb621667a74e33dab1d1b42c30b310bd02",
  #"3a6094eb4b7a33686455b757e9452d574095ca868272d4ecd4906abfe0f18938",
  #"6e6e0a64fdfd44ab8b2914e54f6949e9e83c8e27e0b39990423adfd7a8f98405",
  #"d11b0c380e9e8fd18ce55b95116444caf34ac73ffc5ae5c0df93d7b4fc72497a",
  #"fd2231a8b067a91e9ab62cee72f6b68468ddf6836ee553f407c83fe51ad100bb",
  #"0a87b5887955ebbffb37023af4d5dcf5d2e85d34ca7303205fc46807f094277c",
  #"2f4dbe168eaee4f597e9ca0b28967daded1ce36c6312e30b1c82bce8b1b560bd",
  #"bb14263e498ce68169aa03d8b71965740e971a514968d26f9d4fb2f917083364",
  #"86f656d7058d4f6f425a49edd4d95823d309d3cb4c182afb1f18bca80f1e52eb",
  #"4f8a0a7e2421d371500aadb6b9eebcf2fa0c336fc9bb4ea21cf9b0f15d80e072",
  #"c2ea3c44bf2ca8896186d7bb4a65b2325b5a3526ac7e1970318981712cf1f72a",
  #"3a6f8b5945e4cf531a6aa5ad048af34c1cf455789a2a67ac1d33dd5daf0b1280",
  #"bcb3b328937a90a0b5ba269a35a08ba75701c25ccdd700f4b3970f9d99f8538c",
  #"983c215ecc1e75c5a8629f9abfb1bbecad46639fdd330780eacd97d518146199",
  #"0c978987e45ed560059a09aa432806f301a901bfa1465ded90d1e23a8ab6af2a",
  #"78cda475e9e229c5f4361e9f41224cf1e05246d2bd5ef0a7212abb090d6ab7ef",
  #"185ed179a88c625f0a4a1c4f9092800834fce6ec323a274094fab88f1f2751f0",
  #"6bba90ec34cbf48490fd408d6277998a076f5b9957b63f7314c1ae3bd7e14584",
  #"1a7a2100a13d4f0fe7a855cb6482d019587debf69ec6871c5cd1015759b85ace",
  #"c9d34a7b410eda44b1e75647c04d08fbd1b46cd0c7b332ce217e59cb14e3869f",
  #"e17c662793d0435a17558cfbd25376ef00e3107411b83818a5ade373951fdfb9",
  #"6c8324493a5a91e1b11d12bd4bda9748cf3335d0f1721d1e1fdd275a511b8c94",
  #"d66bcf84654513a3a4c05f7ef632e0d7bbe1d95931252ca9c73cc4758c6c6051",
  #"d0aae844eef3ab12ec1c94c95c88fd30b05dc4acb09e7da1b832d5145607b992",
  #"a6cd163320ab03bc40c045b782bca21d1326dcaf20b17164f653b586cf5878b0",
  #"c7cf8d5fdd2c306eb8bfa122621a63d6dd5d043ba80c256d40672aec892dfcc7",
]

pub const reset_signature: List<ByteArray> = [
  #"a90daae11c05427a5caa11d4c1ff5bb564b7c71055630ac06c16595b0a02be65",
  #"c3717930502e854f811cf1e57d10126223d8c16a49e464959609af62c6db0ab7",
  #"bc6b8d7558f06e2a0117d0c2478897011a2fca8c8dc55567858830665978f240",
  #"59f53ff57de1c9308103a39b6350b4cee52a6ca910bd4219a8302cdc6a42b204",
  #"ae2252d6572be4e4917deb63fdb3eab632e33b85277ff1225f1863dbdecaa3f3",
  #"615d4bcfda76a8af97bf3f325a29504a338183d42bb478f06f6c5b25e996ca58",
  #"682f8ac3b12211cf41ab03ce74c0066e7cfe32cd95687faf36bcf835a9f5c980",
  #"c10bf3f12760209d83f8a86eda428038c06c0cd911888681879e2f91b07dd15f",
  #"f6d53ebc4ff4b09fc2bc99db818ba1cd6fd1f622dac970b829ca6015a9356ac9",
  #"c9eb81ede1ebbf740e80d7bae171f36f83f2e379244ad4e06d909213a8e48d29",
  #"2af09cef41c59eb7bd01712661c12986e07e27c1c3e339e0d2f063e8354c5dee",
  #"2e7aa3a15ed144b6c4fe47b0dc3c80c2641718d785aedf63729f2df4d680faa2",
  #"32fa6bf7137766693fa1a357c5457e17bfb016e369cf4b72eab186d52b653662",
  #"7f200ce9eb5d1e46f351a4fc3632a87c1319992afac0c7c937017f8f88c0a349",
  #"b2399bf10b6d138a57c75dd1c46c30e7444c0753905e3b50ebf032d62923860e",
  #"78d7cad5c7cc221a45c5e78498491fac7a872ab2f3ad666adceb68318ab40240",
  #"dbe1f19fc663e7c6e8232d35bc1e19820b258f5c2c15a33c903e749198520cca",
  #"94db22b4b4c866d9b6bdd844f03317504e509ea3317e8d94c2f089048634b16c",
  #"c00d121688f5779a4575cb87dee4a4514e4f00b55d896173d9fb54e4e7b5f6ef",
  #"50e1345f67731759c34ad719663e3bf54fd2da0f41c446513c2a7e4681853c57",
  #"9821ff188c902ab7ae8a8a241ae86197f203e5d80d7ba33aef0546d70b8e6406",
  #"fe1f6752b82f2e04b519a3beae2583d8bdc8e2f1bb4fc194a01f3c5365ddd0ef",
  #"5d2aa0a4fe450b5b810e0dabbcabfe9f9fd8d356731b7cfaaace79cd6c92e219",
  #"c6bebf21f16e08a87cbcf2901b9c20c0271ff18b4ca8b4accd46d1e7631565a0",
  #"9ef268b6ebb6a466f79e19a2cbb3860a96ba17121feb67c3afa1454c6d9cb83a",
  #"b0b3791e308e41f4df7d98f79d945cc9841fa21f00e1f6194ca52b5d96649ff1",
  #"d5a35656b27991a8d53c51fbb702de0289171fe5aed0e951a30b71a40789279d",
  #"d21c67525f21b0b1b5d1af2f6f3ebcc8105d40574994bf0e9bce7bbedf53461c",
  #"23e7ff26747501b9c254039a9ee00d26ff2e60e83a1d38b83652d78a39414eb6",
  #"05c35aee64962adaf0b0d9380622f30bfeacc1109c4fff269243dae83cc2789d",
  #"2f619988982e222c42490fb24668b72e99be452c6e2a57fa28670dda699cd4f3",
  #"2eaa78067b7e1335a1222d6e2ef608f803459cdcf91788bb9d7701cb788d2464",
  #"e231866ac960678e6cdd361068a5f6d7c84a25ee15e92ee3296293e40318cd72",
  #"fc029501b8148302d0517848cab66b7037eb2cfea4fc2bda30225b959e1cca7a",
  #"d07696df143ad08524d0da349943fe5245f2e6b7fd622a78687b17f60d64506b",
  #"379c995a249b28420700a4208475abde2a3059b3c4443d920712de94902e3f54",
  #"6582ae56f1f5a87651e3423464ebb5499165e908314ca61c120475bbf36e6163",
  #"b1d7177067938140abf542b3a8c09f21b5f9c51b51a1331eb32de3e110f663ca",
  #"09f47d4dbe92a697b9e454a0cc34ddf556f27acb42edf2b873e08436be77435b",
  #"fa7c4a3db1afa717233b73119819e921781cb47a6c004319cfbfa79693b4e5ec",
  #"c92775240ac08af093b58091db3109367e04c81c3533a2259e341bf4d5a7fb32",
  #"2a1ad02956d71eaac8f7bfcf7ce49ce361ed5e898aa2fbaabc25fbe8b99ee273",
  #"359513ff42be79afd0771e8e1ae22aa69ea96d47f379d1c10a5d118394c33796",
  #"296667a31de9e35100073d44dfaf80ce323b405a6727de1b2169c04208d6d42f",
  #"071f143b86c13f4a597a3c14d340bfa1f89ca7e4bcff96c03e08f5568099a59e",
  #"ee090d987748e1b2055f05ed84469a60300c58865625eeb03a92c6748505065c",
  #"cfc7e22417337bb32d774c4725b5d31287227eea901331132dc11e34cf769aeb",
  #"41ab1b0c0bce9bd283826bd37d5d54453445a3a589a99aba185b8ddc5598c133",
  #"63555981c230921777121143ee34ae782c808eecf3a74b2fe3215370af6e28e4",
  #"96c30e8c0b611735065e044096738f608f690a8feb8f47a402bc460f27cabe8a",
  #"deacac53f6fcbb78ca02383aaf8f393190bfaa2506980aa88f2f69167d9403ff",
  #"bc5b19558078c260d0e4da2a420a5f309adf918a07419f9aabe5581e69721e4e",
  #"157ebbac13c34c2edf48724c1046cd81ffc8c4cd6da0a4bd2fad62fbdc75cd05",
  #"bcb3b328937a90a0b5ba269a35a08ba75701c25ccdd700f4b3970f9d99f8538c",
  #"60644b98bd346da2745a3273c5e5bb12c523d516c6fb8f81c34f161f73828ef3",
  #"06b773240158d29caff4b54648abc25da49382000d8630185b27c676ca22cbbd",
  #"096d0b5b00dbce31336012a85288e199f0f02be8d2ddc8d115ecd56fc2655187",
  #"f842b490c92feece68a5b918fcef8a8e6a684edd046fe5dcd37b92c4019c1ed2",
  #"2aa236f8a8c97e8620fdfd6d34b99e52da2e88dbe389d7afce1f94ccce0a7868",
  #"bfbca5e7e241b56b4558f72aa8468561b3cde77da45752366cf13b168bb87416",
  #"8821413c7025da8021dba11a32064a6db6cca1c4722b3e1999e2d14970125979",
  #"b7cc804cb6b5be4503fac1414f237a8dd7d118c97276b4d7455c4cb40e368342",
  #"b74137829e931a4c6ee781c3d53ddacf22b51e7354e6de93b7e32ccac7914a33",
  #"f16fb4e0b7d855384669aae52687163f8ab8008a0e3cdce7a8a6bfd365504b77",
  #"a7d815d08140255ccebfdef8506d042aa997ed29b6fdb9065992a91b00175971",
  #"7ce09554e7773d51acab55dea280631bb29725af12e1c06b7f3ad74543408cef",
  #"c7cf8d5fdd2c306eb8bfa122621a63d6dd5d043ba80c256d40672aec892dfcc7",
]


test firewall_recovers_after_silence() {
  let leaf = key_id(demo_pubkey)
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let root = blake2b_256(bytearray.concat(blake2b_256(bytearray.concat(leaf, l1)), right))
  let lock = Firewall { ..sample(), recovery_root: root }
  run(
    lock,
    Recover { index: 0, pubkey: demo_pubkey, signature: recover_signature, proof: [l1, right] },
    at(9_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_recovery_before_silence() fail {
  let leaf = key_id(demo_pubkey)
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let root = blake2b_256(bytearray.concat(blake2b_256(bytearray.concat(leaf, l1)), right))
  run(
    Firewall { ..sample(), recovery_root: root },
    Recover { index: 0, pubkey: demo_pubkey, signature: recover_signature, proof: [l1, right] },
    at(1_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_recovery_of_a_different_amount() fail {
  let leaf = key_id(demo_pubkey)
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let root = blake2b_256(bytearray.concat(blake2b_256(bytearray.concat(leaf, l1)), right))
  run(
    Firewall { ..sample(), recovery_root: root },
    Recover { index: 0, pubkey: demo_pubkey, signature: recover_signature, proof: [l1, right] },
    at(9_000, [], [pay_script_bare(ben_script, 4_999_999)], 4_999_999),
  )
}

test firewall_refuses_a_used_recovery_leaf() fail {
  let leaf = key_id(demo_pubkey)
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let root = blake2b_256(bytearray.concat(blake2b_256(bytearray.concat(leaf, l1)), right))
  run(
    Firewall { ..sample(), recovery_root: root, used_mask: 1 },
    Recover { index: 0, pubkey: demo_pubkey, signature: recover_signature, proof: [l1, right] },
    at(9_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_reset_rearms_and_burns_the_leaf() {
  let leaf = key_id(demo_pubkey)
  let l1 = blake2b_256("l1")
  let right = blake2b_256(bytearray.concat(blake2b_256("l2"), blake2b_256("l3")))
  let root = blake2b_256(bytearray.concat(blake2b_256(bytearray.concat(leaf, l1)), right))
  let lock = Firewall { ..sample(), recovery_root: root }
  let next =
    Firewall {
      ..lock,
      silent_after: 3_609_000,
      heartbeat_tip: blake2b_256("rearm"),
      heartbeats_left: 4,
      used_mask: 1,
    }
  run(
    lock,
    Reset {
      index: 0,
      pubkey: demo_pubkey,
      signature: reset_signature,
      proof: [l1, right],
      next_tip: blake2b_256("rearm"),
      next_deadline: 3_609_000,
      heartbeats: 4,
    },
    at(9_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000),
  )
}

// A Withdraw with a backdated lower bound and no upper bound is valid forever,
// so it would work after the silence deadline. It must be refused.
test firewall_refuses_a_backdated_withdraw() fail {
  run(
    sample(),
    Withdraw,
    at_open(4_999, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_a_heartbeat_that_stays_valid_forever() fail {
  let lock = sample()
  let next =
    Firewall { ..lock, heartbeat_tip: "alive", heartbeats_left: 1, silent_after: 9_000 }
  run(
    lock,
    Heartbeat { reveal: "alive", next_deadline: 9_000 },
    at_open(1_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000),
  )
}

// A Withdraw that expires by the deadline is the only kind accepted.
test firewall_accepts_a_withdraw_that_expires_before_the_deadline() {
  run(
    sample(),
    Withdraw,
    at(4_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}
