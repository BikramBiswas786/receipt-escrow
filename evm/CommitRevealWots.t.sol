// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./CommitRevealWots.sol";

contract CommitRevealActor {
    function commit(CommitRevealWots v, address to, bytes32 salt, bytes32 digest) external returns (bytes32) {
        return v.commit(to, salt, digest);
    }

    function open(CommitRevealWots v, address to, bytes32 salt, bytes32 digest) external {
        v.open(to, salt, digest);
    }
}

contract CommitRevealWotsTest {
    event Measured(uint256 gasUsed);

    CommitRevealWots verifier;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    bytes32 nonce = bytes32(uint256(1));
    bytes32 sigHash = keccak256("wots");
    address constant HEVM = 0x7109709ECfa91a80626fF3989D68f67F5b1DD12D;

    function roll(uint256 n) internal {
        (bool ok, ) = HEVM.call(abi.encodeWithSignature("roll(uint256)", n));
        require(ok, "roll");
    }

    function setUp() public {
        verifier = new CommitRevealWots();
    }

    function test_revealPaysCommittedRecipient() public {
        bytes32 lockHash = verifier.commit(alice, nonce, sigHash);
        require(verifier.beneficiaryOf(lockHash) == alice, "committed");
        roll(block.number + 1);
        require(verifier.reveal(alice, nonce, sigHash), "reveal");
    }

    function test_strangerCannotCancel() public {
        CommitRevealActor actor = new CommitRevealActor();
        actor.commit(verifier, alice, nonce, sigHash);
        roll(block.number + 1);
        (bool stranger, ) = address(verifier).call(
            abi.encodeWithSelector(verifier.open.selector, alice, nonce, sigHash)
        );
        require(!stranger, "stranger cancelled");
        actor.open(verifier, alice, nonce, sigHash);
        require(verifier.beneficiaryOf(keccak256(abi.encodePacked(alice, nonce, sigHash))) == address(0), "cleared");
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
