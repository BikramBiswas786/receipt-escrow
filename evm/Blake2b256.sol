// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

/// @title Blake2b256
/// @notice RFC 7693 BLAKE2b-256 (unkeyed, 32-byte digest) on the EIP-152
///         blake2f precompile (address 0x09, 12 rounds).
///
/// The precompile input is exactly 213 bytes: 4-byte big-endian rounds,
/// eight little-endian state words, sixteen little-endian message words,
/// two little-endian counter words, and a one-byte final flag (0 or 1).
/// Message bytes are copied in order. That is the little-endian word layout.
///
/// A message whose length is a multiple of 128 is finished on that last full
/// block. No extra empty block is added. The empty string is one all-zero
/// block with counter 0 and the final flag set.
library Blake2b256 {
    function digest(bytes memory input) internal view returns (bytes32 result) {
        uint256 checkpoint;
        assembly {
            checkpoint := mload(0x40)
        }
        result = _digest(input);
        assembly {
            mstore(0x40, checkpoint)
        }
    }

    function _digest(bytes memory input) private view returns (bytes32 result) {
        bytes memory state = new bytes(64);
        _init(state);

        uint256 length = input.length;
        uint256 offset = 0;
        while (true) {
            uint256 remaining = length - offset;
            uint256 take = remaining;
            bool last = true;
            if (remaining > 128) {
                take = 128;
                last = false;
            }
            _compress(state, input, offset, take, offset + take, last);
            if (last) break;
            offset += take;
        }

        assembly {
            result := mload(add(state, 32))
        }
    }

    /// @dev h[0] = IV0 xor 0x01010020 (digest length 32, key length 0, fanout 1, depth 1).
    function _init(bytes memory state) private pure {
        _store(state, 0, 0x6a09e667f2bdc928);
        _store(state, 8, 0xbb67ae8584caa73b);
        _store(state, 16, 0x3c6ef372fe94f82b);
        _store(state, 24, 0xa54ff53a5f1d36f1);
        _store(state, 32, 0x510e527fade682d1);
        _store(state, 40, 0x9b05688c2b3e6c1f);
        _store(state, 48, 0x1f83d9abfb41bd6b);
        _store(state, 56, 0x5be0cd19137e2179);
    }

    function _store(bytes memory buf, uint256 off, uint64 value) private pure {
        assembly {
            let p := add(add(buf, 32), off)
            for { let b := 0 } lt(b, 8) { b := add(b, 1) } {
                mstore8(add(p, b), and(shr(mul(b, 8), value), 0xff))
            }
        }
    }

    function _compress(
        bytes memory state,
        bytes memory input,
        uint256 offset,
        uint256 take,
        uint256 t0,
        bool last
    ) private view {
        assembly {
            let h := add(state, 32)
            let args := mload(0x40)
            for { let i := 0 } lt(i, 224) { i := add(i, 32) } {
                mstore(add(args, i), 0)
            }
            mstore(0x40, add(args, 224))

            // rounds = 12, big-endian
            mstore8(add(args, 3), 12)

            // state is already eight little-endian words
            let copied := staticcall(gas(), 4, h, 64, add(args, 4), 64)
            if iszero(copied) { revert(0, 0) }

            // raw message bytes, zero-padded to 128
            if gt(take, 0) {
                let src := add(add(input, 32), offset)
                copied := staticcall(gas(), 4, src, take, add(args, 68), take)
                if iszero(copied) { revert(0, 0) }
            }

            for { let b := 0 } lt(b, 8) { b := add(b, 1) } {
                mstore8(add(args, add(196, b)), and(shr(mul(b, 8), t0), 0xff))
            }
            if last {
                mstore8(add(args, 212), 1)
            }

            // output overwrites the running state; args already holds the old state
            let ok := staticcall(gas(), 9, args, 213, h, 64)
            if iszero(ok) { revert(0, 0) }
        }
    }

    /// @dev blake2b-256 of exactly 32 bytes. Same bytes as `digest` of those 32 bytes.
    function hash32(bytes32 data) internal view returns (bytes32 result) {
        result = _hashWords(data, bytes32(0), 32, false);
    }

    /// @dev blake2b-256 of two concatenated 32-byte words.
    function hashPair(bytes32 left, bytes32 right) internal view returns (bytes32 result) {
        result = _hashWords(left, right, 64, true);
    }

    function _hashWords(bytes32 first, bytes32 second, uint256 t0, bool pair) private view returns (bytes32 result) {
        uint256 checkpoint;
        assembly {
            checkpoint := mload(0x40)
        }
        bytes memory state = new bytes(64);
        _init(state);
        assembly {
            let h := add(state, 32)
            let args := mload(0x40)
            for { let i := 0 } lt(i, 224) { i := add(i, 32) } {
                mstore(add(args, i), 0)
            }
            mstore8(add(args, 3), 12)
            let copied := staticcall(gas(), 4, h, 64, add(args, 4), 64)
            if iszero(copied) { revert(0, 0) }
            mstore(add(args, 68), first)
            if pair {
                mstore(add(args, 100), second)
            }
            for { let b := 0 } lt(b, 8) { b := add(b, 1) } {
                mstore8(add(args, add(196, b)), and(shr(mul(b, 8), t0), 0xff))
            }
            mstore8(add(args, 212), 1)
            let ok := staticcall(gas(), 9, args, 213, h, 64)
            if iszero(ok) { revert(0, 0) }
            result := mload(h)
            mstore(0x40, checkpoint)
        }
    }
}
