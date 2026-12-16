// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./Blake2b256.sol";

interface IColdVerifier {
    function verifyRecover(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32[4] calldata proof
    ) external view returns (bool);
}

/**
 * @title KeelFirewall
 * @notice EVM cold path for the same Winternitz rules as firewall.ak, on chain 1.
 *
 * Not deployed. Not audited. Not an EIP-8141 frame. Not a bridge.
 * Not the preprod vault. That vault is still the older script.
 *
 * Chain 1 is in the digest, so a Cardano (chain 0) signature does not verify.
 * `amount` is wei. `start` is POSIX milliseconds. recover() accepts it only
 * inside a one-hour window of block.timestamp. Sixteen leaves, four siblings.
 *
 * `coldVerifier` starts as this contract, which runs the BLAKE2b Winternitz check.
 * The primary can point it at KeccakWotsVerifier for the keccak256 walk, or back
 * here for the Cardano-compatible walk. The other contract is called with staticcall.
 * This file does not implement ML-DSA or EIP-8141. An external verifier is trusted
 * for its boolean; this contract does not compare that verifier's root to recoveryRoot.
 */
contract KeelFirewall {
    bytes32 public immutable recoveryRoot;
    bytes28 public immutable beneficiary;
    address payable public immutable payee;
    address public coldVerifier;
    address public primary;
    uint256 public silenceDeadline;
    uint16 public usedMask;

    uint256 public constant MAX_HEARTBEAT_EXTENSION = 90 days;
    uint256 public constant REPLAY_WINDOW = 1 hours;
    uint8 public constant CHAIN_EVM = 1;

    error AfterSilence();
    error StillSilent();
    error LeafAlreadyUsed();
    error BadProof();
    error NotPrimary();
    error BadSignature();
    error OutsideWindow();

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
        coldVerifier = address(this);
        silenceDeadline = block.timestamp + initialSilence;
    }

    /// @notice Point the cold path at another contract. Passing this contract's
    ///         address restores the Winternitz check. Not an ML-DSA swap.
    function setColdVerifier(address next) external {
        if (msg.sender != primary) revert NotPrimary();
        if (next == address(0)) revert BadProof();
        coldVerifier = next;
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

    /// @dev 0x00 || chain 1 || 0x01 || script hash || u64be wei || u64be start_ms || index.
    function boundDigest(uint64 amount, uint64 start, uint8 index) public view returns (bytes32) {
        return Blake2b256.digest(abi.encodePacked(hex"000101", beneficiary, amount, start, index));
    }

    function timeOk(uint64 start) public view returns (bool) {
        uint256 sec = uint256(start) / 1000;
        return block.timestamp >= sec && block.timestamp <= sec + REPLAY_WINDOW;
    }

    function verifyRecover(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32[4] calldata proof
    ) external view returns (bool) {
        return _accepts(amount, start, index, signature, proof);
    }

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
        bytes32[4] calldata proof
    ) external {
        if (block.timestamp < silenceDeadline) revert StillSilent();
        if (!timeOk(start)) revert OutsideWindow();
        if (index > 15 || (usedMask & uint16(1 << index)) != 0) revert LeafAlreadyUsed();
        if (!_accepts(amount, start, index, signature, proof)) revert BadProof();
        usedMask |= uint16(1 << index);
        (bool ok, ) = payee.call{value: amount}("");
        require(ok, "sweep failed");
    }

    function _accepts(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32[4] calldata proof
    ) private view returns (bool) {
        if (index > 15) return false;
        if (coldVerifier != address(this)) {
            (bool ok, bytes memory data) = coldVerifier.staticcall(
                abi.encodeWithSelector(
                    IColdVerifier.verifyRecover.selector,
                    amount,
                    start,
                    index,
                    signature,
                    proof
                )
            );
            return ok && data.length >= 32 && abi.decode(data, (bool));
        }
        if (signature.length != 2144) return false;
        return _leaf(amount, start, index, signature, proof) == recoveryRoot;
    }

    function _leaf(
        uint64 amount,
        uint64 start,
        uint8 index,
        bytes calldata signature,
        bytes32[4] calldata proof
    ) private view returns (bytes32) {
        bytes32 id = keyIdFor(boundDigest(amount, start, index), signature);
        return _root(id, index, proof);
    }

    function _nibble(bytes32 message, uint256 index) private pure returns (uint256) {
        uint8 b = uint8(message[index / 2]);
        return index % 2 == 0 ? b >> 4 : b & 0x0f;
    }

    function _step(bytes32 cur, uint256 n) private view returns (bytes32) {
        for (uint256 k = 0; k < n; k++) cur = Blake2b256.hash32(cur);
        return cur;
    }

    function _root(bytes32 leaf, uint8 index, bytes32[4] calldata proof) private view returns (bytes32 node) {
        node = leaf;
        uint256 cursor = index;
        for (uint256 depth = 0; depth < 4; depth++) {
            node = cursor % 2 == 0
                ? Blake2b256.hashPair(node, proof[depth])
                : Blake2b256.hashPair(proof[depth], node);
            cursor /= 2;
        }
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
