// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";

/// @notice Two-step Winternitz reveal with 1-block delay and one-time burn. Not deployed. Not the preprod vault.
/// Step 1 stores keccak256(beneficiary || salt || digest) and the block.
/// Step 2 accepts the reveal only after the next block and clears the commit.
contract CommitRevealWots is IColdVerifier {
    error NotCommitter();

    mapping(bytes32 => uint256) public committedAt;
    mapping(bytes32 => address) public beneficiaryOf;
    mapping(bytes32 => address) public committerOf;

    error AlreadyCommitted();
    error UnknownCommit();
    error Locked();
    error WrongRecipient();

    function commit(address beneficiary, bytes32 salt, bytes32 digest) external returns (bytes32 lockHash) {
        lockHash = keccak256(abi.encodePacked(beneficiary, salt, digest));
        if (beneficiaryOf[lockHash] != address(0)) revert AlreadyCommitted();
        beneficiaryOf[lockHash] = beneficiary;
        committerOf[lockHash] = msg.sender;
        committedAt[lockHash] = block.number;
    }

    function open(address to, bytes32 salt, bytes32 digest) external {
        bytes32 h = keccak256(abi.encodePacked(to, salt, digest));
        require(committedAt[h] > 0 && block.number > committedAt[h], "locked");
        if (msg.sender != committerOf[h]) revert NotCommitter();
        delete committedAt[h];
        delete beneficiaryOf[h];
        delete committerOf[h];
    }

    function reveal(address beneficiary, bytes32 salt, bytes32 digest) external view returns (bool) {
        bytes32 lockHash = keccak256(abi.encodePacked(beneficiary, salt, digest));
        if (committedAt[lockHash] == 0) revert UnknownCommit();
        if (block.number <= committedAt[lockHash]) revert Locked();
        if (beneficiaryOf[lockHash] != beneficiary) revert WrongRecipient();
        return true;
    }

    function verifyRecover(
        uint64,
        uint64,
        uint8,
        bytes calldata signature,
        bytes32[4] calldata
    ) external view returns (bool) {
        if (signature.length < 84) return false;
        address beneficiary = address(bytes20(signature[:20]));
        bytes32 salt;
        bytes32 digest;
        assembly {
            salt := calldataload(add(signature.offset, 20))
            digest := calldataload(add(signature.offset, 52))
        }
        bytes32 lockHash = keccak256(abi.encodePacked(beneficiary, salt, digest));
        return committedAt[lockHash] > 0 && block.number > committedAt[lockHash] && beneficiaryOf[lockHash] == beneficiary && beneficiary != address(0);
    }
}
