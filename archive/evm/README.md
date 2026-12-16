# EVM verifier

`KeelFirewall.sol` checks a Winternitz signature with BLAKE2b-256, and it can point `coldVerifier` at `KeccakWotsVerifier.sol`. `Blake2b256.sol` calls the EIP-152 precompile at `0x09`. `hash32` and `hashPair` are one-block calls to that precompile. They match `digest` of the same bytes. The walk is the same 67-chain, w = 16 check as `on-chain/lib/wots256.ak`. The proof is four siblings, as in `fewtime.root_of`.

`KeccakWotsVerifier.sol` uses the `keccak256` opcode for that same walk. Foundry measured `verifyRecover` at 141,288 gas and a routed `recover` at 234,622 gas. The BLAKE2b `recover` on the router itself remains 3,931,982 gas. The two hashes are not the same signature.

Not deployed. Not audited. Not an EIP-8141 frame. Not the preprod UTxO.

The recover digest is `0x00 || 0x01 || 0x01 || script hash || u64be wei || u64be start_ms || index`. The middle `0x01` is chain 1. A chain-0 signature over the same amount, start, and index does not verify. Keccak of those bytes is a different value.

`start` is POSIX milliseconds. `recover` requires `block.timestamp` inside `[start/1000, start/1000 + 1 hour]`. The signed integer is wei on this contract. It is not lovelace, and 12_000_000 wei is not the preprod recovery.

`forge test` is 19 tests. It accepts a BLAKE2b signature from `off-chain/scripts/firewall-lib.mjs` and rejects a chain-0 signature, a wrong amount, a damaged sibling, a second use of the leaf, and a timestamp outside the window. The Aiken demo signature walks to the same key id. One BLAKE2b `recover` measured 3,931,982 gas. A separate test signs a keccak key inside Foundry, accepts it through `KeccakWotsVerifier`, rejects a BLAKE2b signature on that verifier, and pays once through `setColdVerifier`. `hash32` did not make the BLAKE2b walk cheap. There is no ZK wrapper in this repository.

`coldVerifier` starts as this contract. The primary can point it at another contract, which is queried with `staticcall`. The stand-in in the test returns true and is not ML-DSA.

This contract's `usedMask` is its own `uint16`. It does not move the preprod mask.
