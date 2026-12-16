use aiken/collection/list
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray
use wots256.{verify}

/// Depth-12 sparse Merkle accumulator over BLAKE2b-256 Winternitz keys.
/// 4096 one-time leaves. The spent set is 512 bytes, one bit per leaf.
/// firewall.ak is not this validator and is not modified.
pub const depth: Int = 12

pub const leaf_count: Int = 4096

pub const mask_bytes: Int = 512

pub type XmssDatum {
  root: ByteArray,
  spent: ByteArray,
}

pub type XmssRedeemer {
  index: Int,
  message: ByteArray,
  pubkey: List<ByteArray>,
  signature: List<ByteArray>,
  proof: List<ByteArray>,
}

pub fn pow2(n: Int) -> Int {
  if n <= 0 {
    1
  } else {
    2 * pow2(n - 1)
  }
}

pub fn zeros(n: Int) -> ByteArray {
  if n <= 0 {
    #""
  } else if n == 1 {
    #"00"
  } else {
    let half = zeros(n / 2)
    let doubled = bytearray.concat(half, half)
    if n % 2 == 0 {
      doubled
    } else {
      bytearray.concat(doubled, #"00")
    }
  }
}

pub fn mask_bit(mask: ByteArray, index: Int) -> Bool {
  let byte = bytearray.at(mask, index / 8)
  (byte / pow2(index % 8)) % 2 == 1
}

fn from_byte(b: Int) -> ByteArray {
  bytearray.from_int_big_endian(b, 1)
}

pub fn mask_set(mask: ByteArray, index: Int) -> ByteArray {
  let i = index / 8
  let next = bytearray.at(mask, i) + pow2(index % 8)
  let n = bytearray.length(mask)
  if i == 0 {
    bytearray.concat(from_byte(next), bytearray.slice(mask, 1, n - 1))
  } else if i == n - 1 {
    bytearray.concat(bytearray.slice(mask, 0, i - 1), from_byte(next))
  } else {
    bytearray.concat(
      bytearray.slice(mask, 0, i - 1),
      bytearray.concat(from_byte(next), bytearray.slice(mask, i + 1, n - 1)),
    )
  }
}

fn parent(left: ByteArray, right: ByteArray) -> ByteArray {
  blake2b_256(bytearray.concat(left, right))
}

pub fn key_id(pubkey: List<ByteArray>) -> ByteArray {
  blake2b_256(list.foldl(pubkey, #"", fn(part, acc) { bytearray.concat(acc, part) }))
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

pub fn opens(datum: XmssDatum, redeemer: XmssRedeemer) -> Bool {
  let leaf = key_id(redeemer.pubkey)
  and {
    bytearray.length(datum.spent) == mask_bytes,
    redeemer.index >= 0,
    redeemer.index < leaf_count,
    !mask_bit(datum.spent, redeemer.index),
    list.length(redeemer.proof) == depth,
    root_of(leaf, redeemer.index, redeemer.proof) == datum.root,
    verify(redeemer.pubkey, redeemer.signature, redeemer.message),
  }
}

pub fn advance(datum: XmssDatum, redeemer: XmssRedeemer) -> XmssDatum {
  XmssDatum { root: datum.root, spent: mask_set(datum.spent, redeemer.index) }
}

pub const demo_message: ByteArray = #"3771cec11e071c8246801252271986b5fbf078400403c1a7372d7b254baa496f"

pub const demo_root: ByteArray = #"583e2321ee161b423e94828cf2cf2d19793b3de83cc4e8684ce05bad0549095d"

pub const demo_pubkey: List<ByteArray> = [
    #"ca2b4ac0aafc77536cf23f546fd3d42602c82745d4862ad351ca588beea6340b",
    #"09e0de6b966a7a8c328781b9e5de87975a562927ac68aa1ef4adbc7457a0d96a",
    #"3d19a96ccfaa24fb7026892f1bfb36397bb3d4ce811d49b2c371d4a68e9330d7",
    #"d5a1bb978622885be7e7a2ffe05e8c4d96a500bf7de4b1cf643c921dbf9ba341",
    #"ba52e1725a2810bea02de1470484c71e781bd09f3a79762ce998998ce1727ba7",
    #"ceb30cca23f32871b45744d57e280662c1a46305af13556d5b4d634c597505af",
    #"ad760c63811ac6c63c19edcd439b3b03252bd6a1a7ab52d9d5a87270795b3a5c",
    #"094c8ffe168aaa63befbf1cb0832ca00697bb2c375ce48ccd1c94aed6566bf61",
    #"ba11fd6b4f748f2d222564834309b03f2d9ae635016e59ef3f0e92ccb287eae5",
    #"a8f8bf7267dccb330579f13223abdab254dd441a350141ca1bf24d8e41d9ce6c",
    #"520f9eb65bdb4167322632cd139b4c85dc11a57b84c4ac0e3ae1c220c7d9f20a",
    #"3d2c51157248e8a961785635908035bc358a197c6a691c03a6593cc2130fb491",
    #"5ca453cd00689304498574358bb30f1005b9b6f88eb89c4f35e352775fbabd1a",
    #"58a248462b450b96d6987157a80b30f7fe1e5bdc6b432796438a123d103319c2",
    #"bb792fcb8362a0fc20f0d96443ca908516777f7111cb88be4d140101016f6e9a",
    #"3eca47e1492ac358da2a0bdaf1118978a53e2115d1fcdf295e6e455ffdf7cb3e",
    #"b5fb6b3aa4f95bf5ef5f6cd46f807d05d97c7187cfc885db30163813c1052d7c",
    #"d7f2842afc725d60bc47b02aedb34026cee933f61f3b1f8beaced91d715f110d",
    #"952bc15cd667cc920b40fc4a562ca395e24cc7f3d57ae986f1d6acfdaf5f2b7c",
    #"a9a221c02b1ac4a46d9cd14a3e44c8d4c4c615ef40e03dee4ebc792cf25f915b",
    #"1fe1e6d30a2976c7c5f8c2b1ab9a56cc866d081f3e3d112756f3cfc3f0ea071a",
    #"76d368be9e87fc7177a0c93f0eaa20553a791b4e0df10644e9fb9dcc792d5ff8",
    #"8c2db5325a2c74c0bca69c64ef2f89306bb522a8e865d0880035e3ed3025c88f",
    #"7036217b9634692540b38f69104764070bb6dc3fad235ac857f91c0ad6cc0c9c",
    #"70a66d39364e589a367a93242925274009883734c248ac9bca4357d546a2db21",
    #"b83fdc99cefe9fa5a3ab46b859c6c9f9ab92ebf89284d19045956caeb1ae124a",
    #"8a21c032848f9b2d95bf284377e07065156fac2dc86cc4aee9ec3d983eeddcc9",
    #"75bfe85606a6b7c1b5e1c433035319f19f846b808b055a37c0dcb0b06e62cfa4",
    #"356a57ead3cfea33b9a0e614f2226125dbbe411dbecebcb58c314a262a27d59e",
    #"5a849680fcf6ed0cb893072c1748973dd1ad5a7ac37433ea8740591967b7f7ff",
    #"f8c7211be5bf8cf11de777d6088b45d7bef5c7c774ada1005908779d2e6dd1c8",
    #"1ce2d08102c3ac60de24cad2e4d0b621c2cff1e4538562143864f0f8ea25a32e",
    #"0d1b8686aae3a11a0e6e55aa44699d9e141270f2f9d4dfdb22ea07050ed777e7",
    #"0c22767e4324ab2deb3ef8bfc387f484f232be80ac2a869a6305f5aa1112a3cb",
    #"1c64036346fd87208fb94345fd269f12d4d48c0bbe743b752ecab43d589bee90",
    #"0c3ec6fa8d181c57d4bacc89778204767a228c74ac65148f3857662acd4fdfb5",
    #"1c68352a79213d6552b3edbb8a531d4a5ba74c2d064701815bf59abd212c035d",
    #"59fa7d71a657bce6c6649d57049cb55ab8a3aabb9aeacd49368135945f60111d",
    #"d61ecf19624d3e16f8d4cd6127145dbeda5f871456b48c999823a9fbd76c76bd",
    #"3a2e86fa915d6695c37c43e2934ff240816bd1c95932be428e2afccdffe60102",
    #"bd1872112272831aa1a137c3814b929d21889cf6c22df1699db7753e847916ab",
    #"572f0f3edebc3aa6683949d69c2f3208a58d999a142b75cdf8f29e7eb952be70",
    #"97d8c3e02032f420eaa6a8d6a70699288f0476db1cba11f365e937d85cdf3b81",
    #"b46a47346c074b86fc03a30e10b24182d01dd6125ae4999748c02673e761151f",
    #"a6b6fe254975363868874087a4a68d0725664bd8ae9f90eefcb00e46abf599be",
    #"7c78ba7a76798ed92ecb8d4d7e4d8aa234976052cfe7c85625fb97843fbe7c4b",
    #"4dc974e8bf2dc5f4d6ed4f3cebac60cdacc563ceb55bac9934c61e408590c92a",
    #"a8aae36b3d1425d4f9609be3fa3c3b6b81790e8fc9ada65b362f23f1f01b9d29",
    #"b7742a30c49e6f7fe7506081d594f564bb481201908fa9121a9bac83e44f8eb4",
    #"584025485c13f8c198af9f02b6de73120fe4039935ef2966edbc41f88dd576b0",
    #"11fa1a045c59660a4481d260e2974f835c0e493ee474df7d66827ba2e7bb7b2c",
    #"e6bcabb54361d5559be4edb58154dd20472ea612c7c0a895d6b49348d497cc5f",
    #"a0a80bd827cb7ff8a92a68e2404b71adf0a1d0bbb429ba074445b73f3145077a",
    #"2f351d790671999fb344cd397380e3f1f338d53329a80d08e13c5ba816f0e011",
    #"7928902f06225deaae3caa322b8ba4b1544a74dfe23e43360bb314ef3d28c19a",
    #"105291ed36a8c14c983a9cf98996739936182e8379572020cbfa0b86da00b9a2",
    #"6ec45a5d2b6959e16c00e1462d6210a883b059c3d02d85d25d724d32c02441e1",
    #"529396ebd67b20189ea46c62b3dab46f6d65877389b03af3fac3a42d37f554d2",
    #"e1e0bf87588f3777161fdddd129d809286bff304c445bf2381fc9ff1d32ebf96",
    #"17fba93488310f37444267cac5f8f90be7e00144364c843123790e852545c84e",
    #"49714463116bd5f02df5325827939f074187daba360bbcc85153d5b8a073c231",
    #"3757ddc867a30ce55095d7c932fc4378d9f90814c3a727faf985e6c93657532f",
    #"fc149e594afd6db2ed738cedc6deff9e85407e7779076e19487175ce1a43335c",
    #"29a709a3789db7efe81048cfabd2bb0fa63a9185f5fd97463b4d23976982d2b2",
    #"d596c935ceadf873bcba6df4a1e0810e76983c47811ecfd37f6c32eb27bd913e",
    #"10e11d6482aad3ba9ef40316c2c03d384e7a8ac290e018d1ada6607d25faf6bc",
    #"1b6733e2b617b59bbfdec58f6e68e0a611e1cfa1672485ca10ec3a42b54a3fdd"
  ]

pub const demo_signature: List<ByteArray> = [
    #"1737df1476d2388680eccf1f6f5a958e09cf03926d9707f1e4a56043a4aab497",
    #"b0d5e738254882f87cb42c1b2f33729410f0105190079251e6ec9c23caba953e",
    #"48484894f0937cb6ddcf0e05055d29b01cb9c02b40c5494c922476f7d580ab32",
    #"f133374b06f0877610d36c6b7abeae62d3afc7413a4f9d0fbbb6f08fda85a30b",
    #"9064273b9d5f12034adc09ae6cb53456c6f39741381c5244e742672b06bb7c4c",
    #"83542fb3a9e1e02a66f6b65ca73a8429225ee1e3a68a815c17bb96c9ad768b32",
    #"1cf2dd4e496223f4019631df7e6937d9e6fa7aa6b3e63b5911132cb0c72725cb",
    #"80330d2b010dd2ba9822e47b2599e83db1bbcde0db4169aaefb371c28e8100cd",
    #"fa2c11bbb08b2ff2d74cf1ea12db5f3b677b5be88ed861ca1fd10c228590b018",
    #"1688a9361d10b6c907a3e0f849b69e37bcf2f99bc13091c704223799c6a1a61e",
    #"1f3b515c316d1f1f7e3fb750b033b63fff369bc42c684627fbcf15ca7d1e5faf",
    #"25722b95004723e3a5cc426a8a943b6e12fede77198e320dbd26f070b0be76bb",
    #"58bb94276330c62991af95f64ba5c5daa20cf4812a4f050d5b643a249f7bb88c",
    #"f6ebeb9d31888a45999631fcf7e8f92cdd78f0414b5c66fc54030bc9fbe45b55",
    #"2fbe4317bd7e922126d4f12af8b03c4fec51e26dda24133b8483ebdb21235578",
    #"f46ede78773f0830435b031feeedf5a5f83a7d0c6887cf3d8a78d4162d00f6d7",
    #"25e824b310fb70e64b3f73b3d9ecb2444f09cdd2f0aedc1e5816191068c9da11",
    #"bced72ebbe18e71858060782343b14ab8433c4fbea06d779054277d2c5182e36",
    #"7bae22654fb9e2c7e440b976c91e10c8fb3b0d8c75e44d3f34f7388ef5ee674e",
    #"e9f423a7d16cedc333fb34c00090745d5d27a08b2e68f24bfa2fe97b7c68efb3",
    #"02bfad0f79ee964566c4fa8cf60f2e3c7cfb3e02a14e2bec465055e395a81d0e",
    #"59c166075a5b07a77180dd5adab2a1d0c1ab0c5787047b8cbfb572c5d3595a74",
    #"5e50ae93aaeb00b6eb0e0d9d0004639572841f47420d7c750efc48a4dfa9c22e",
    #"5f6e36d71754f896c940228555dc333c32261d815d0342d82918bcd5a3583e5b",
    #"d6e6d663e9c29ea08e064a41bfd3960c727d9bd696f20ff67ca3f86f48a7cba6",
    #"240e7b353179262e7d008ef00068122b455c5f944bdfe0da6a4828644c761f16",
    #"d48c59a3f3fae3fcb08b5f1bc394fc8895db784ab052c226be31482834662690",
    #"9893898eccf4e33a6c8e04d1186daaf6285b5d70a49d8acd96179bdb42395ccc",
    #"fc300441052f6590ac4b64640b447560842d8e1a42183586030fa11ee98a3bdf",
    #"e959799528aed451def63eb8def830f92d84a52f8030af2cb4717ae390d0041f",
    #"d49fda55b39323b0a18096c89e67f85ff7618a8d2f081a727c9ff359a178c714",
    #"d982b0f4a41addde3255febf8918d40d82c04197a1409db09c7fb6758fd3e734",
    #"0d1b8686aae3a11a0e6e55aa44699d9e141270f2f9d4dfdb22ea07050ed777e7",
    #"6f5d9d81a60853bf6eda70851f11b55d6ff8e0c32cc8e63fb620ef706cd4576a",
    #"1c64036346fd87208fb94345fd269f12d4d48c0bbe743b752ecab43d589bee90",
    #"29719cc788c96be13790eedd9c721d083505f0d36edb85e5230502b09215d23a",
    #"673c26f06fe9f47f3b97d5c5a8bbe46ad10fd01686c407d7aab8d70e233959c5",
    #"053865db70ecfc0876ffa7bfd37acd239f592902090fcc10e8e7605e8be449d8",
    #"89aa5ef7a24626fe8e2e4f3d7461da2793125e7cf100174034f6e23e4f3b49bf",
    #"46f88df4685951bd746444e92174f926f8505298b743cdec3f823c9db9feb6ee",
    #"20dd7411964b50affda261522e936c2dab9fd55df07b68cc9d68de51a0759be5",
    #"0ca992c3a74abe66f7aa21c389175d3ddb8de7b1c30de8a6c9522e2f26020556",
    #"0e18385c67ed3ba1c99bad62efdab3720b237e2226db46c46a506a6312aed8a4",
    #"dd19294f9c4accbe518739c716adcc66c7cdbd7665f2a24b3855b0768e7fca41",
    #"d192180e3230b489a5236a39a6151b75de500975579f4120ff32e5dc2fc472d7",
    #"bbb780e4fe19d9c3cceca62aa48b59d50f607a5e29371217e780757db49dfbdd",
    #"02077bcd18d2be52bd92036e14ca3241629065cf7769850df3b3f9df97ba806f",
    #"3158eae3649ef8f7bfdd97d1a769a5deba529a6b33cc88e624475d3ee531ec18",
    #"4ed1cab201e1cd10cdd489522ebfd5449dbe52b810f9aec5b420ec58e5391dc0",
    #"d755ccd9654ff63cd43bec9409723c735195e503715d59f17f82f4a4bc1621fc",
    #"2be8ece9db1d66798a37bcbd799c8b73b8b16838df92d012a31476f3459abb2c",
    #"1e4a263771a32fe671d504a6b6dc89f8bdb10d6c59c0eb5caa24a84c5c026300",
    #"1d000bab04e8f774edf9f92751c5ff27e455d75d551dac7b7b2234094c6a5c11",
    #"882c95c8a0860bfa7dbc2107bfdc8212bb8015e819d7a5a2d8b8cf1bd20b9349",
    #"b654f3ef63203f5b33d3f06ba68684b1977fb757e6c27da00cf64266900866ae",
    #"203423abc89c022fcb04bf1b213658e150ef75608da47ad0c53aec12e9f3c98a",
    #"a2fb928019d78dbceedd165288ceb78b654d51b1fce0d7494fc58c3b8d525419",
    #"08e8c34e2851c367ae38670405244af59b6430b833eeb490bda2fc5efdaa6a72",
    #"9c5f77dbde64f96c00e23e0de0c0426ac7b34518dfedb4ba9ff2dbd21decbd13",
    #"9ddbdaef3387a2468b06cf61e181b560ff1222603ff23de3756477e5766b18bc",
    #"cd593648dde3c0feef1f239d6bdcfda12f082caf99ff3397704fed924598f5ab",
    #"634d0e4d49a8bde3ba634735dff811fabb4c8d9899bb14a927c75fadb1080b06",
    #"c348053c7d3b7c71a2533bb4bb7ce8fc7776aac2036720a2f6e78956af8f94df",
    #"29a709a3789db7efe81048cfabd2bb0fa63a9185f5fd97463b4d23976982d2b2",
    #"decf6a64f19f66b9261a206dc062f1eb39e8e0165fb727f0f9dff9ba8e176fd7",
    #"aa3c2ff2e6ce89cc7be7ca1fe24b2dd051fc3e057eafe588450b22f7316322ee",
    #"94b3b50a4cd2a84f4f56e1884010a904050ff41dfc515b4b66f3c718c6da43cb"
  ]

pub const demo_proof: List<ByteArray> = [
    #"9e16a4f390e1a39e60ca93cd96765f31a5091a5bcf6659a38c101ca3a44cbd1e",
    #"c048cedddb77135a642ed1adab26341620c22c2437ffbeaa892177b0964be7d0",
    #"4c9e1d6c2335164cfc9c00a72190f1aa02d735e6395861ddfc211eaf4897eea5",
    #"743083376334c2ad0dd82453fc9026b1152272b85cb5a302246ad42a98704a32",
    #"fc4d5109ddb69d37e00c5a3bf12cb9adfcee393e1d7a92829cd5ac1d2938d040",
    #"303d870fa82cac671bfa08e4df916287c9d8d98b6d065232a1651948ceda87d3",
    #"9f6b7c82a2013d4bea5c8399d32fa92ece1e558d7a0b52253dd4546ab1891832",
    #"d56e257fab331ae63b21967aeb786d855c494be6df9f6ea8c2b2349689ac5627",
    #"4aaea08e717db8639e91c3d716c245e380e2837660b807e61d0d0d2bc577f9d1",
    #"941c8b0d87f1a6dbe9735187d3bf97bc6a6801af80777a1561f40e73a4d47224",
    #"1dc97954300def96f460831deb78bde9d35ee241f2ea1a71e1087e57b267ed47",
    #"776e9fbcc4cd66add7ba130dcb7c4cea0afba2e890e8f4796cca30ea76d01682"
  ]

pub fn demo_redeemer() -> XmssRedeemer {
  XmssRedeemer {
    index: 0,
    message: demo_message,
    pubkey: demo_pubkey,
    signature: demo_signature,
    proof: demo_proof,
  }
}

pub fn demo_datum() -> XmssDatum {
  XmssDatum { root: demo_root, spent: zeros(mask_bytes) }
}

test mask_roundtrip() {
  let m = zeros(mask_bytes)
  mask_bit(mask_set(m, 0), 0) && mask_bit(mask_set(m, 4095), 4095) && !mask_bit(mask_set(m, 0), 1)
}

test merkle_root_matches_independent_vector() {
  let leaf = key_id(demo_pubkey)
  root_of(leaf, 0, demo_proof) == demo_root
}

test wots_leaf_opens_once() {
  let datum = demo_datum()
  let redeemer = demo_redeemer()
  opens(datum, redeemer) && !opens(advance(datum, redeemer), redeemer)
}

test swapped_sibling_is_refused() fail {
  let datum = demo_datum()
  let redeemer = demo_redeemer()
  expect [a, b, ..rest] = redeemer.proof
  let bad = XmssRedeemer { ..redeemer, proof: list.concat([b, a], rest) }
  opens(datum, bad)
}
