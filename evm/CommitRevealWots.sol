// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";

/// @notice Two-step Winternitz reveal. Not deployed. Not the preprod vault.
/// Step 1 stores keccak256(beneficiary || nonce || sigHash).
/// Step 2 accepts the reveal only for that beneficiary.
contract CommitRevealWots is IColdVerifier {
    mapping(bytes32 => address) public beneficiaryOf;

    error AlreadyCommitted();
    error UnknownCommit();
    error WrongRecipient();

    function commit(address beneficiary, bytes32 nonce, bytes32 sigHash) external returns (bytes32 lockHash) {
        lockHash = keccak256(abi.encodePacked(beneficiary, nonce, sigHash));
        if (beneficiaryOf[lockHash] != address(0)) revert AlreadyCommitted();
        beneficiaryOf[lockHash] = beneficiary;
    }

    function reveal(address beneficiary, bytes32 nonce, bytes32 sigHash) external view returns (bool) {
        bytes32 lockHash = keccak256(abi.encodePacked(beneficiary, nonce, sigHash));
        address committed = beneficiaryOf[lockHash];
        if (committed == address(0)) revert UnknownCommit();
        if (committed != beneficiary) revert WrongRecipient();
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
        bytes32 nonce;
        bytes32 sigHash;
        assembly {
            nonce := calldataload(add(signature.offset, 20))
            sigHash := calldataload(add(signature.offset, 52))
        }
        bytes32 lockHash = keccak256(abi.encodePacked(beneficiary, nonce, sigHash));
        return beneficiaryOf[lockHash] == beneficiary && beneficiary != address(0);
    }
}
