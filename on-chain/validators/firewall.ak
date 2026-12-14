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
use cold.{accepts}
use fewtime.{bit_on, key_id, member, root_of, set_bit, zero_siblings}
use wots256.{demo_pubkey}

/// A treasury firewall. Primary signers can withdraw only while they are
/// still checking in. Each check-in reveals the next hash in a chain and
/// pushes the silence deadline forward, at most 90 days at a time. After
/// silence, one unused leaf from a sixteen-leaf set can drain the vault or
/// re-arm it. That key signs a 32-byte digest bound to chain 0. The datum
/// stores a commitment to the deadline, not the deadline.
/// Ninety days, in POSIX milliseconds.
pub const window_ms: Int = 7_776_000_000

/// Cardano is chain 0. Chain 1 is the EVM verifier. The bytes are not interchangeable.
pub const chain_cardano: Int = 0

pub type Firewall {
  family: ByteArray,
  version: Int,
  authorizer: Credential,
  silent_commit: ByteArray,
  heartbeat_tip: ByteArray,
  heartbeats_left: Int,
  recovery_root: ByteArray,
  used_mask: Int,
  beneficiary: Credential,
  require_script: Bool,
}

pub type Action {
  Heartbeat {
    reveal: ByteArray,
    deadline: Int,
    salt: ByteArray,
    next_deadline: Int,
    next_salt: ByteArray,
  }
  Withdraw { deadline: Int, salt: ByteArray }
  Recover {
    index: Int,
    pubkey: List<ByteArray>,
    signature: List<ByteArray>,
    proof: List<ByteArray>,
    deadline: Int,
    salt: ByteArray,
  }
  Reset {
    index: Int,
    pubkey: List<ByteArray>,
    signature: List<ByteArray>,
    proof: List<ByteArray>,
    deadline: Int,
    salt: ByteArray,
    next_tip: ByteArray,
    next_deadline: Int,
    next_salt: ByteArray,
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
    let profile = lock.family != #"" && lock.version >= 1
    let clean = is_zero(mint)
    when redeemer is {
      Heartbeat { reveal, deadline, salt, next_deadline, next_salt } ->
        and {
          profile,
          clean,
          before_deadline(validity_range, deadline),
          opens(lock.silent_commit, deadline, salt),
          lock.heartbeats_left > 0,
          blake2b_256(reveal) == lock.heartbeat_tip,
          next_deadline > start,
          next_deadline > deadline,
          next_deadline <= start + window_ms,
          bytearray.length(next_salt) == 32,
          continued(
            tx,
            Script(own_hash),
            own.output.value,
            Firewall {
              ..lock,
              heartbeat_tip: reveal,
              heartbeats_left: lock.heartbeats_left - 1,
              silent_commit: seal_deadline(next_deadline, next_salt),
            },
          ),
        }
      Withdraw { deadline, salt } ->
        and {
          profile,
          clean,
          before_deadline(validity_range, deadline),
          opens(lock.silent_commit, deadline, salt),
          destination_ok(lock),
          is_authorized(lock.authorizer, extra_signatories, withdrawals),
          paid_exact(tx, lock.beneficiary, own.output.value),
        }
      Recover { index, pubkey, signature, proof, deadline, salt } ->
        and {
          profile,
          clean,
          after_deadline(start, deadline),
          opens(lock.silent_commit, deadline, salt),
          destination_ok(lock),
          leaf_ok(lock, index, pubkey, proof),
          accepts(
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
        deadline,
        salt,
        next_tip,
        next_deadline,
        next_salt,
        heartbeats,
      } ->
        and {
          profile,
          clean,
          after_deadline(start, deadline),
          opens(lock.silent_commit, deadline, salt),
          leaf_ok(lock, index, pubkey, proof),
          heartbeats >= 1,
          heartbeats <= 64,
          bytearray.length(next_tip) == 32,
          bytearray.length(next_salt) == 32,
          next_deadline > start,
          next_deadline <= start + window_ms,
          accepts(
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
              silent_commit: seal_deadline(next_deadline, next_salt),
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

fn seal_deadline(deadline: Int, salt: ByteArray) -> ByteArray {
  blake2b_256(bytearray.concat(bytearray.from_int_big_endian(deadline, 8), salt))
}

fn opens(commit: ByteArray, deadline: Int, salt: ByteArray) -> Bool {
  and {
    bytearray.length(salt) == 32,
    seal_deadline(deadline, salt) == commit,
  }
}

/// The upper bound is the only proof the transaction cannot land after the deadline.
fn before_deadline(range: Interval, deadline: Int) -> Bool {
  when range.upper_bound.bound_type is {
    Finite(end) -> end <= deadline
    _ -> False
  }
}

fn after_deadline(start: Int, deadline: Int) -> Bool {
  start >= deadline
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
        bytearray.from_int_big_endian(chain_cardano, 1),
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
        bytearray.from_int_big_endian(chain_cardano, 1),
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

const open_salt: ByteArray =
  #"1111111111111111111111111111111111111111111111111111111111111111"

const next_salt: ByteArray =
  #"2222222222222222222222222222222222222222222222222222222222222222"

fn sample() -> Firewall {
  Firewall {
    family: #"6b65656c",
    version: 1,
    authorizer: VerificationKey(signer),
    silent_commit: seal_deadline(5_000, open_salt),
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

fn beat(reveal: ByteArray, next_deadline: Int) -> Action {
  Heartbeat {
    reveal,
    deadline: 5_000,
    salt: open_salt,
    next_deadline,
    next_salt,
  }
}

fn take() -> Action {
  Withdraw { deadline: 5_000, salt: open_salt }
}

fn cold(signature: List<ByteArray>, proof: List<ByteArray>) -> Action {
  Recover {
    index: 0,
    pubkey: demo_pubkey,
    signature,
    proof,
    deadline: 5_000,
    salt: open_salt,
  }
}

fn armed(root: ByteArray) -> Firewall {
  Firewall { ..sample(), recovery_root: root }
}

test firewall_heartbeat_extends_the_deadline() {
  let lock = sample()
  let next =
    Firewall {
      ..lock,
      heartbeat_tip: "alive",
      heartbeats_left: 1,
      silent_commit: seal_deadline(9_000, next_salt),
    }
  run(lock, beat("alive", 9_000), at(1_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000))
}

test firewall_refuses_a_late_heartbeat() fail {
  run(sample(), beat("alive", 9_000), at(5_000, [], [], 5_000_000))
}

test firewall_refuses_a_heartbeat_past_the_window() fail {
  run(sample(), beat("alive", 1_000 + window_ms + 1), at(1_000, [], [], 5_000_000))
}

test firewall_refuses_a_wrong_heartbeat() fail {
  run(sample(), beat("dead", 9_000), at(1_000, [], [], 5_000_000))
}

test firewall_refuses_a_heartbeat_with_the_wrong_salt() fail {
  run(
    sample(),
    Heartbeat {
      reveal: "alive",
      deadline: 5_000,
      salt: next_salt,
      next_deadline: 9_000,
      next_salt,
    },
    at(1_000, [], [], 5_000_000),
  )
}

test firewall_withdraws_while_the_signers_are_alive() {
  run(sample(), take(), at(1_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000))
}

test firewall_refuses_withdraw_after_silence() fail {
  run(sample(), take(), at(5_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000))
}

test firewall_refuses_withdraw_to_the_wrong_script() fail {
  run(sample(), take(), at(1_000, [signer], [pay_script_bare(other, 5_000_000)], 5_000_000))
}

test firewall_refuses_withdraw_onto_a_classical_key() fail {
  run(sample(), take(), at(1_000, [signer], [pay_key(signer, 5_000_000)], 5_000_000))
}

test firewall_refuses_an_unsigned_withdraw() fail {
  run(sample(), take(), at(1_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000))
}

pub const recover_signature: List<ByteArray> = [
  #"5b7ddec4e8f616f99969eb37d16b1e4b22469e7d7f9d81839af92f89145875f1",
  #"36c3f2c42c6e364eeabfd7f212abac27e0f07f154d7c5806fd14a1edc644a99a",
  #"71cb376bd3d7169ee6964ed36f0e7625b63fe2846836cb7ba1cb3c2662206fe8",
  #"59f53ff57de1c9308103a39b6350b4cee52a6ca910bd4219a8302cdc6a42b204",
  #"5eb8be9859849a4ff3fe6942f9f730327c24433046ecfa52286fa18b3d61a078",
  #"1e512fc1c8edb8743880e24bf4756e04431a9900d425f42b39a9b2eeb48c9f83",
  #"baa21cd3f17ccb26ec11bc4f116ab9f2b8a91b5db075fef2ee7eac07389af726",
  #"0c67840e821676efff1844b5d602bab90c1e3b2aaaf636cb2d596531f1c74b85",
  #"800ed1c8c382a03ebeefd82a1abb1874759822f11aed0df8ac9c0dc4abc8c873",
  #"5de7f703c87b0bf0efb016c76f725014aed540024879c39ee1aaad346be6d1b0",
  #"2af09cef41c59eb7bd01712661c12986e07e27c1c3e339e0d2f063e8354c5dee",
  #"4fe7bb63acbc4099c38fb18cb67a5acd6a19b75075f74b7ac8f40c50846e5f67",
  #"a04cabc7618d0b8fe2c7449010268e9c1cfb9a7e196730d7763961e416990566",
  #"fa82e65279c6d95354251a5cb0d0de28485c6994ceba00d4348f16292d9d085e",
  #"2e5bad52a0c07e206aee8129e4724336769bf23808626bfbc44c1e4370dd5019",
  #"e22dbc7f05bde9ae72ad9df62f999ce55c7f3a862991a4c012270f4237189c16",
  #"440e1148f0f390859ccb2d223724db57c49042ccf579965d317d4655c276823b",
  #"4f7c220a6b066e07a473d6d8a52c7f3c234b67d90d58ce1ee90de2525bd61278",
  #"5a3d73204f7bd0fc684b309a65070111d324444d84c2770dbde2937bee308650",
  #"50e1345f67731759c34ad719663e3bf54fd2da0f41c446513c2a7e4681853c57",
  #"e277eb200796a8e45f2994365f1e9c6140febf3d86945c1448f75a14fcfd052c",
  #"cbaa9f9c2d857b47c7cc3d77b1ab4d5c12ee44d74c249ec1c67a80e961a1facb",
  #"5d2aa0a4fe450b5b810e0dabbcabfe9f9fd8d356731b7cfaaace79cd6c92e219",
  #"35e6ae4447560e82486d9d1a93ccfde348edab23fa6340c3d45b28d6b6b93648",
  #"beead57316c7dd0ae40f25d10425e33a41b436851d4cea5f6af1a4685f8cac14",
  #"1c2b7ff5713adcf2b30bc6cdb8d113c6e6f8cd0ffb8d52816a7c1dc26b68b1dd",
  #"92a28bb8ccd8264aff260473dd95ecef303645ea84ef741c9e3fd512e04afeb8",
  #"54ba122224aceae5393e7a70978d59db07b1ecd9e1081758b5d309fe7159c88f",
  #"8e9e96bd4d2fb31421212b2b6316b5744f5491506691eb78ba12860d6229da0d",
  #"3e50de484e95912dfd2f9b223c3f51c6e3bd42dcf97dc62499c44619f68d102c",
  #"3f29321c2589a97f5572b4e92cbfb886aeff58a18f93a55b79d7754623cbd73f",
  #"a7fb43aeb5f8a8e797e019baed9a3ceefe842a14a1d14fb18f12e79583274fb3",
  #"3ab738fd5bd8c10a9488d3c058df7a421c4459b33b38abe71f000a0bca419337",
  #"b9c607c9eb835945135c642bbfc29ed66b31f01bfe0dca3846315a3c2455aa34",
  #"5f04fcf3d547faf5fcc8633a69bf8b97d869bc847eda0424c3ccea50076142f1",
  #"0b865730ccd5df050457332ef2668b1bcc22b9a34286795ef272555be07c468a",
  #"d71c2a501bb77889c442af6874c45ef4a1f48a260fef52d5e2cd7cbf002c5dc8",
  #"3899451706dc0abd248264495a78e475f6b28c574667428c60ee020883a2a741",
  #"09f47d4dbe92a697b9e454a0cc34ddf556f27acb42edf2b873e08436be77435b",
  #"736e5262c165aef580e4fe5ef208f08fbb55bf153edbe0710e38d6587f3a628d",
  #"e6a166399e3d980a5c3df118897b606f09bb83e931db46e1b727cb5db9ab3c8a",
  #"75c13c00c883138d78775b537ea13ccb621667a74e33dab1d1b42c30b310bd02",
  #"4d0210bfa4a622a1efce5cd74cf0be09197a244d879c539bd7979efd5273eaa0",
  #"97dfc723e8bf23b595696be4e802870555799111fdb54329b43844a98f9e322a",
  #"61299f34ed4a51ae93182dda2d198475314a79ab97ab8196d1240d7c99992b7e",
  #"f50f2dd5ad3c585bda5c7501b43963705d670302d28a66dc2c723ea9679c2d3b",
  #"7878da11f0977313c6c528ee4e61f216023d5b331d3320c3dc4eef2c5c60a96e",
  #"d19fc7ff793f77502a1919cc74ea4f23713862a0ac173da8ab9542c5c826bb44",
  #"bb14263e498ce68169aa03d8b71965740e971a514968d26f9d4fb2f917083364",
  #"46ddbce68fba514b8a479cf802850fd9127c84a289ed3d803fcb324bfd0acb28",
  #"3db3e9c93850ba6865119e4c1c63a9ee29f4b748ceed22885a4c8c07d28ddcd5",
  #"543ba049c6fa99b2f0c71f455abed7715360656bd7babc954a311c98629570a0",
  #"e8623401740cd43fc4f2965512d55639510b030da81a944f5db19ba9117b5c96",
  #"1ffcea363979991f923968785be3faf6c1353580fe5284910939c8b5b7fa996e",
  #"46ee18e73a072eb6073a07c103aee8c6440688c5ccbde29b6e900742e4b34c73",
  #"997328c050e62dae252d72bb75f6359bf6d2825582a152c0db6a99c66d3a886c",
  #"fa97f6af4ebf9c9206b8124ffb74255eb41d4af7c1eb33b8492efe1f2a187225",
  #"44a39fc8610f06be13286d0e3bdc0eeee61070543bf7ca220faddbbfc63e4c73",
  #"5443e7830aa0c0497c912848b4d245e4893793349b67bd4711d88b04d676519c",
  #"d6b4de0447501f5f59705a91c7729d90c96aeddb9b42eba4441dd70aec9a2a72",
  #"fca5aadc11577ca45c059157f49438703af2acef015ec9f875f9ab493fb1266e",
  #"c4733eb7d0cee7cd894737bbd2734ecca81d91407432f17f0f459bdf9dd5809c",
  #"e5e133dec1b1304344b133a626035aeb91d5808557854f2980eaeb579a627215",
  #"f16fb4e0b7d855384669aae52687163f8ab8008a0e3cdce7a8a6bfd365504b77",
  #"a7d815d08140255ccebfdef8506d042aa997ed29b6fdb9065992a91b00175971",
  #"c4f0406966333d5b8e180f322df31948d6a51d5325bd908c510daf814b547c8d",
  #"8b370294efcae4db557c1d2dbf15f9960a3514ea97bc6d769d1ed5964b164751",
]

pub const reset_signature: List<ByteArray> = [
  #"b32c194427090a5695eaaa03a620d3b1c78c5199dc17afa182f67371cfe20c42",
  #"f9ad91bdbc771a61315e23e1c97c96a9674e473e9504f3fb57ac27a19f9c3fb8",
  #"ca49d3ae5044057d14fb4c61f700f048437e473236d3a982661a1b5a6701a8d6",
  #"86ba2accfa0fb0755b732ff8e768107b101b26e5bbd0f81595ef7b75636c4833",
  #"26c3fae567e0fb40dcd41da60ba39a03a57ca65bab866f0973ce199a6bd51927",
  #"cc6cc98b3ef60fd6e82afa6f6ead4733500ee799247a364cba5847f156f06e86",
  #"600287fd9c09f056efaeb87c7de7f607d119b7b702dcbf38a7cef96e354595f7",
  #"1a91d9ee7c60788245641b87da6e967d0f8cfef8fac4191525000c989cb15fe6",
  #"800ed1c8c382a03ebeefd82a1abb1874759822f11aed0df8ac9c0dc4abc8c873",
  #"8feee52ba18f2f8079fb68464214725d79d0d16299b063b40d2ba0cd466912c7",
  #"6902b45770b8189f159a662a84234b68f1ca0a216d2e0890a84066aec785711f",
  #"d346f492db8a18a901be4d169828be17347910a5392822a7f55ea5d5408a8ec7",
  #"88acee7be7d031155389a9bacabaa32820e4396266925ac3d15d8b569df37be5",
  #"1547657fd2c0f31f89fc6697acf7bafbdac6add739e9f94aaced2b96e8cb83ae",
  #"1c7cb59b5ec44e56fef3ae85cda3782d5dc04d40dae39f60a06e1964c2cd6e9e",
  #"78d7cad5c7cc221a45c5e78498491fac7a872ab2f3ad666adceb68318ab40240",
  #"440e1148f0f390859ccb2d223724db57c49042ccf579965d317d4655c276823b",
  #"cb0f010a4df6f9f739349f030d99782a1b3345c617b7fff154db7f2d03c4e21c",
  #"9e51e26874d7bc06bc46eb3f390b1ff1654e3c4960922dafd9d9c9522fd1e2e2",
  #"fbe3683bb016b34411a9c13c72cedf91f9068656ea4209969cc6a0617e515194",
  #"52b8b0ee00e32350fba9e023c5fa1fa97a467fd4f9e06f7907349bc29cd06c45",
  #"fe1f6752b82f2e04b519a3beae2583d8bdc8e2f1bb4fc194a01f3c5365ddd0ef",
  #"e0b3b0a7efb26a8d0df871470c2ad999f6c21574b5a04b28f42227b2d02f4973",
  #"d400fbfe670fb622d2fbcc35c71a7d4642a3dce30cf8e4ce96fe6215974796d2",
  #"beead57316c7dd0ae40f25d10425e33a41b436851d4cea5f6af1a4685f8cac14",
  #"016227a9be78d979140805cad9eda04ad2c8ccbf9377a16c93ea598f58cc0ea3",
  #"591b19835dc0c5d4a8bd4cf50c2f2030929f5b94f85e41b6c82aa0b2b1d3019e",
  #"54ba122224aceae5393e7a70978d59db07b1ecd9e1081758b5d309fe7159c88f",
  #"3752e8d892d0d4f7f329962ed28096f9e3fc01e1a1361c5ba3236e2363967053",
  #"05c35aee64962adaf0b0d9380622f30bfeacc1109c4fff269243dae83cc2789d",
  #"d95bfb45c558aa92e8f85bfe5c19f2b2d3650297c9302f203ef996ab5d53ef8f",
  #"a7fb43aeb5f8a8e797e019baed9a3ceefe842a14a1d14fb18f12e79583274fb3",
  #"1f48a87188c600e49bda10cab2c1e7d57c967dbbe6e0864284b1aaca6650a220",
  #"8396f672298443ee4e20b12ef2e512b816a4b23639610683706e030f8f482c9e",
  #"af85c23a3dc9ee16946d45c4db8d23670c2eb31e61d9e7d10e4167e348ac64b0",
  #"d729b9c9dc4490b8897bc2d0dd31e0fc66224c4f70ceea195f348c8c73b05cc2",
  #"37158a38404f35a018f620ecaca55a2a30df6abfc822c74209302edc5f81625c",
  #"aeb10649aa95778cb6a62e5e117b6deb5e643c018722a762507e828dc5835d90",
  #"acf61b823d15c29df57ab7916ca89ebf5954e464469ca9828bb07e3d10bb4d0a",
  #"79e5e8c3164d8061a6f58b957879682daee00f1833467876129368420aa4fe53",
  #"033af721097c8df561ea30679978acdbb25120dc3e2752d3f26e78629c34bcd9",
  #"fa13ec9cd20d52491e318537a2da4a26939945839434976e2bdea5b8e31ef092",
  #"b88e5af54ab83ed21fb67b1ab2de0d3a6c5b89bde707dfce7c4d6671c5439c3d",
  #"c962b954de38f2a782e966c804f51bce60ebe57abd42646d2d938359ed33adcf",
  #"5da0f7edcff8207333bd4bb2749940eeb3c4eeca5bbc8239c16fabbeff7b735f",
  #"23bcb5ef1009976386da054b533f1526aaa12c595ff07ee63d4677bee59b3736",
  #"7878da11f0977313c6c528ee4e61f216023d5b331d3320c3dc4eef2c5c60a96e",
  #"41ab1b0c0bce9bd283826bd37d5d54453445a3a589a99aba185b8ddc5598c133",
  #"c9ba0b43574cae8f23c86daf922f6c0ca4e8a2c64546cab27b8ade06c2439de0",
  #"87e1080c470250b99116243c69d7019dcf87d53bfd3ef5294a4f894f81ada15a",
  #"108a85fb009c3cb924e86bb6e7c4fcf896576a029a7fc1d0d85a0086ef552e21",
  #"847e1cb59b55969f5c4e51538293547f846e419e0a534bd8e9410869e39e5a8d",
  #"e8623401740cd43fc4f2965512d55639510b030da81a944f5db19ba9117b5c96",
  #"1ffcea363979991f923968785be3faf6c1353580fe5284910939c8b5b7fa996e",
  #"60644b98bd346da2745a3273c5e5bb12c523d516c6fb8f81c34f161f73828ef3",
  #"b1f6b0ed88053ebf7f64b03653efd2615de62e9960c93aefc1a84c4f0b356a35",
  #"7cd27a783d16b431d16a10b33790331d4862df5b1f120443b28dec365ccae495",
  #"f842b490c92feece68a5b918fcef8a8e6a684edd046fe5dcd37b92c4019c1ed2",
  #"94e671444b40da91e465e803babc3ee06ef0378b6decb97da2cbb01e75453c37",
  #"c8a73c39b5c67ef2c0261ed67159e1f9234242beeef8a9ccdbed2f424595ed93",
  #"fb31afb406c7dc3bf0bc3ee50c28808f9bc65793a33e9f4689a731cec5925c11",
  #"72bc039426bc226d75e5ae3d0a5c5c09f85b7bfee0b5ae1703622dfa55700230",
  #"e5e133dec1b1304344b133a626035aeb91d5808557854f2980eaeb579a627215",
  #"279abbb0b8dd8386728ec7d7170f316b32cbfda61dea1308470f3df8da9bf992",
  #"a7d815d08140255ccebfdef8506d042aa997ed29b6fdb9065992a91b00175971",
  #"e28b739e97281ffdb607ce506ba251a0453cc8615a83f66edd3a9cdcabbdc8d7",
  #"628ec3019fbe795db39db3a4004d4a319182590e6b482d5c9f304e58a26650a9",
]

test firewall_recovers_after_silence() {
  let leaf = key_id(demo_pubkey)
  let proof = zero_siblings()
  let root = root_of(leaf, 0, proof)
  run(
    armed(root),
    cold(recover_signature, proof),
    at(9_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_recovery_before_silence() fail {
  let leaf = key_id(demo_pubkey)
  let proof = zero_siblings()
  run(
    armed(root_of(leaf, 0, proof)),
    cold(recover_signature, proof),
    at(1_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_refuses_recovery_of_a_different_amount() fail {
  let leaf = key_id(demo_pubkey)
  let proof = zero_siblings()
  run(
    armed(root_of(leaf, 0, proof)),
    cold(recover_signature, proof),
    at(9_000, [], [pay_script_bare(ben_script, 4_999_999)], 4_999_999),
  )
}

test firewall_refuses_a_used_recovery_leaf() fail {
  let leaf = key_id(demo_pubkey)
  let proof = zero_siblings()
  run(
    Firewall { ..armed(root_of(leaf, 0, proof)), used_mask: 1 },
    cold(recover_signature, proof),
    at(9_000, [], [pay_script_bare(ben_script, 5_000_000)], 5_000_000),
  )
}

test firewall_reset_rearms_and_burns_the_leaf() {
  let leaf = key_id(demo_pubkey)
  let proof = zero_siblings()
  let root = root_of(leaf, 0, proof)
  let lock = armed(root)
  let next =
    Firewall {
      ..lock,
      silent_commit: seal_deadline(3_609_000, next_salt),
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
      proof: proof,
      deadline: 5_000,
      salt: open_salt,
      next_tip: blake2b_256("rearm"),
      next_deadline: 3_609_000,
      next_salt,
      heartbeats: 4,
    },
    at(9_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000),
  )
}

test firewall_refuses_a_backdated_withdraw() fail {
  run(sample(), take(), at_open(4_999, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000))
}

test firewall_refuses_a_heartbeat_that_stays_valid_forever() fail {
  let next =
    Firewall {
      ..sample(),
      heartbeat_tip: "alive",
      heartbeats_left: 1,
      silent_commit: seal_deadline(9_000, next_salt),
    }
  run(sample(), beat("alive", 9_000), at_open(1_000, [], [pay_script(own_script, 5_000_000, next)], 5_000_000))
}

test firewall_accepts_a_withdraw_that_expires_before_the_deadline() {
  run(sample(), take(), at(4_000, [signer], [pay_script_bare(ben_script, 5_000_000)], 5_000_000))
}
