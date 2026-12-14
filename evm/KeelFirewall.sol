// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./Blake2b256.sol";

/**
 * @title KeelFirewall
 * @notice EVM verifier for the Cardano firewall's blake2b-256 Winternitz leaf.
 *
 * Not deployed. Not audited. Not an EIP-8141 frame. Not a bridge.
 *
 * What matches the preprod script (`wots256.ak`, `fewtime.ak`, `firewall.ak`):
 * - BLAKE2b-256, not keccak
 * - recover digest: 0x00 || 0x01 || script hash || u64be lovelace || u64be start || index
 * - w = 16, 64 message nibbles, 3 checksum nibbles, 67 chains
 * - a chain is hashed (15 - digit) more times to reach the pubkey element
 * - key id is blake2b of the 67 pubkey elements
 * - height-2 proof [sibling, uncle], same bit path as `root_of`
 * - four leaves, bits 0..3
 *
 * What it does not do:
 * - spend the preprod vault, or share that vault's used mask
 * - treat `start` as an Ethereum timestamp (`start` is Cardano POSIX milliseconds)
 * - treat the signed u64 as lovelace when it pays wei
 * - expand the tree to 16 domain-separated leaves (that would be a different signature)
 */
contract KeelFirewall {
    bytes32 public immutable recoveryRoot;
    bytes28 public immutable beneficiary;
    address payable public immutable payee;
    address public primary;
    uint256 public silenceDeadline;
    uint8 public usedMask;

    uint256 public constant MAX_HEARTBEAT_EXTENSION = 90 days;

    error AfterSilence();
    error StillSilent();
    error LeafAlreadyUsed();
    error BadProof();
    error NotPrimary();
    error BadSignature();

    constructor(
        bytes32 root,
        bytes28 cred,
        address payable _payee,
        address signer,
        uint256 initialSilence
    ) {
        recoveryRoot = root;
        beneficiary = cred;
        payee = _payee;
        primary = signer;
        silenceDeadline = block.timestamp + initialSilence;
    }

    receive() external payable {}

    function withdrawHot(uint256 amount) external {
        if (msg.sender != primary) revert NotPrimary();
        if (block.timestamp >= silenceDeadline) revert AfterSilence();
        (bool ok, ) = payee.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function heartbeat(uint256 extension) external {
        if (msg.sender != primary) revert NotPrimary();
        if (block.timestamp >= silenceDeadline) revert AfterSilence();
        require(extension > 0 && extension <= MAX_HEARTBEAT_EXTENSION, "window");
        silenceDeadline = block.timestamp + extension;
    }

    /// @dev The 47-byte Cardano recover preimage, hashed with blake2b-256.
    function boundDigest(uint64 amount, uint64 start, uint8 index) public view returns (bytes32) {
        return Blake2b256.digest(abi.encodePacked(hex"0001", beneficiary, amount, start, index));
    }

    function verifyRecover(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32 sibling,
        bytes32 uncle
    ) external view returns (bool) {
        if (index > 3 || signature.length != 2144) return false;
        bytes32 leaf = keyIdFor(boundDigest(amount, start, index), signature);
        return _root(leaf, index, sibling, uncle) == recoveryRoot;
    }

    /// @dev Walk a 67-chain signature. Exposed so the Aiken demo vector can be checked on its own.
    function keyIdFor(bytes32 message, bytes calldata signature) public view returns (bytes32) {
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
        return Blake2b256.digest(tails);
    }

    function recover(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32 sibling,
        bytes32 uncle
    ) external {
        if (block.timestamp < silenceDeadline) revert StillSilent();
        if (index > 3 || (usedMask & uint8(1 << index)) != 0) revert LeafAlreadyUsed();
        if (!this.verifyRecover(amount, start, index, signature, sibling, uncle)) revert BadProof();
        usedMask |= uint8(1 << index);
        (bool ok, ) = payee.call{value: amount}("");
        require(ok, "sweep failed");
    }

    function _nibble(bytes32 message, uint256 index) private pure returns (uint256) {
        uint8 b = uint8(message[index / 2]);
        return index % 2 == 0 ? b >> 4 : b & 0x0f;
    }

    function _step(bytes32 cur, uint256 n) private view returns (bytes32) {
        for (uint256 k = 0; k < n; k++) {
            cur = _hash32(cur);
        }
        return cur;
    }

    function _hash32(bytes32 value) private view returns (bytes32 out) {
        uint256 checkpoint;
        assembly {
            checkpoint := mload(0x40)
        }
        bytes memory buf = new bytes(32);
        assembly {
            mstore(add(buf, 32), value)
        }
        out = Blake2b256.digest(buf);
        assembly {
            mstore(0x40, checkpoint)
        }
    }

    function _hashPair(bytes32 left, bytes32 right) private view returns (bytes32 out) {
        uint256 checkpoint;
        assembly {
            checkpoint := mload(0x40)
        }
        bytes memory buf = new bytes(64);
        assembly {
            mstore(add(buf, 32), left)
            mstore(add(buf, 64), right)
        }
        out = Blake2b256.digest(buf);
        assembly {
            mstore(0x40, checkpoint)
        }
    }

    function _root(bytes32 leaf, uint8 index, bytes32 sibling, bytes32 uncle) private view returns (bytes32) {
        bytes32 first = index % 2 == 0 ? _hashPair(leaf, sibling) : _hashPair(sibling, leaf);
        if (index / 2 == 0) return _hashPair(first, uncle);
        return _hashPair(uncle, first);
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
