# EVM verifier

`KeelFirewall.sol` checks the Cardano firewall signature with BLAKE2b-256. `Blake2b256.sol` calls the EIP-152 precompile at `0x09`. The walk is the same 67-chain, w = 16 Winternitz check as `on-chain/lib/wots256.ak`, and the proof is the same `[sibling, uncle]` path as `fewtime.root_of`.

Not deployed. Not audited. Not an EIP-8141 frame. Not the preprod UTxO.

`forge test` accepts a signature from `off-chain/scripts/firewall-lib.mjs`, and rejects a wrong amount, a swapped sibling, and a second use of the leaf. The Aiken demo signature in `wots256.ak` walks to the same key id. Gas for one check is about 4.2M.

The recover digest is `0x00 || 0x01 || script hash || u64be lovelace || u64be start || index`. Keccak of those bytes is a different value and is not what this contract hashes.

This contract's `usedMask` is its own storage. It does not move the preprod mask. The signed `start` is not an Ethereum timestamp. The signed amount is wei here and lovelace on Cardano.
