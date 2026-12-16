// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";

/**
 * @title KeccakWotsVerifier
 * @notice 67-chain Winternitz (w = 16) cold check using the keccak256 opcode.
 *
 * Same digit and checksum layout as on-chain/lib/wots256.ak and KeelFirewall.keyIdFor.
 * The hash is keccak256, not BLAKE2b-256. A Cardano signature does not verify here.
 * Not deployed. Not audited. Not ML-DSA. Not EIP-8141.
 *
 * KeelFirewall trusts this contract's boolean when it is the coldVerifier.
 * It does not re-check the firewall's own BLAKE2b recoveryRoot.
 */
contract KeccakWotsVerifier is IColdVerifier {
    bytes32 public immutable recoveryRoot;
    bytes28 public immutable beneficiary;

    error BadSignature();

    constructor(bytes32 root, bytes28 cred) {
        recoveryRoot = root;
        beneficiary = cred;
    }

    function boundDigest(uint64 amount, uint64 start, uint8 index) public view returns (bytes32) {
        return keccak256(abi.encodePacked(hex"000101", beneficiary, amount, start, index));
    }

    function verifyRecover(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32[4] calldata proof
    ) external view returns (bool) {
        if (index > 15 || signature.length != 2144) return false;
        bytes32 id = keyIdFor(boundDigest(amount, start, index), signature);
        return openedRoot(id, index, proof) == recoveryRoot;
    }

    function keyIdFor(bytes32 message, bytes calldata signature) public pure returns (bytes32) {
        if (signature.length != 2144) revert BadSignature();
        bytes memory tails = new bytes(2144);
        uint256 sum;
        for (uint256 i = 0; i < 64; i++) {
            uint256 steps = 15 - _nibble(message, i);
            sum += steps;
            _write(tails, i, _step(_word(signature, i), steps));
        }
        _write(tails, 64, _step(_word(signature, 64), 15 - (sum / 256)));
        _write(tails, 65, _step(_word(signature, 65), 15 - ((sum / 16) % 16)));
        _write(tails, 66, _step(_word(signature, 66), 15 - (sum % 16)));
        return keccak256(tails);
    }

    function openedRoot(bytes32 leaf, uint8 index, bytes32[4] calldata proof) public pure returns (bytes32 node) {
        node = leaf;
        uint256 cursor = index;
        for (uint256 depth = 0; depth < 4; depth++) {
            bytes32 side = proof[depth];
            node = cursor % 2 == 0 ? keccak256(abi.encodePacked(node, side)) : keccak256(abi.encodePacked(side, node));
            cursor /= 2;
        }
    }

    function _nibble(bytes32 message, uint256 index) private pure returns (uint256) {
        uint8 b = uint8(message[index / 2]);
        return index % 2 == 0 ? b >> 4 : b & 0x0f;
    }

    function _step(bytes32 cur, uint256 n) private pure returns (bytes32) {
        for (uint256 k = 0; k < n; k++) cur = keccak256(abi.encodePacked(cur));
        return cur;
    }

    function _write(bytes memory tails, uint256 index, bytes32 word) private pure {
        assembly {
            mstore(add(add(tails, 32), mul(index, 32)), word)
        }
    }

    function _word(bytes calldata buf, uint256 index) private pure returns (bytes32 w) {
        assembly {
            w := calldataload(add(buf.offset, mul(index, 32)))
        }
    }
}
