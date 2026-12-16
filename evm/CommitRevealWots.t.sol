// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./CommitRevealWots.sol";

contract CommitRevealWotsTest {
    event Measured(uint256 gasUsed);

    CommitRevealWots verifier;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    bytes32 nonce = bytes32(uint256(1));
    bytes32 sigHash = keccak256("wots");

    function setUp() public {
        verifier = new CommitRevealWots();
    }

    function test_revealPaysCommittedRecipient() public {
        bytes32 lockHash = verifier.commit(alice, nonce, sigHash);
        require(verifier.beneficiaryOf(lockHash) == alice, "committed");
        require(verifier.reveal(alice, nonce, sigHash), "reveal");
    }

    function test_frontRunToAnotherRecipientReverts() public {
        verifier.commit(alice, nonce, sigHash);
        (bool ok, ) = address(verifier).call(
            abi.encodeWithSelector(verifier.reveal.selector, bob, nonce, sigHash)
        );
        require(!ok, "front-run");
    }

    function test_verifyRecoverRejectsUncommittedSignature() public view {
        bytes memory signature = abi.encodePacked(alice, nonce, sigHash);
        bytes32[4] memory proof = [bytes32(0), bytes32(0), bytes32(0), bytes32(0)];
        require(!verifier.verifyRecover(1, 1, 0, signature, proof), "uncommitted");
    }

    function test_gasOfCommit() public {
        uint256 before = gasleft();
        verifier.commit(alice, nonce, sigHash);
        emit Measured(before - gasleft());
    }
}
