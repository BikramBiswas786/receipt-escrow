// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";
import "./ParityVector.sol";

interface IVm {
    function deal(address who, uint256 amount) external;
    function warp(uint256 timestamp) external;
    function prank(address sender) external;
}

contract AcceptAll {
    function verifyRecover(uint64, uint64, uint8, bytes calldata, bytes32[4] calldata)
        external
        pure
        returns (bool)
    {
        return true;
    }
}

/// @notice Executes a chain-1 blake2b Winternitz signature inside the EVM.
contract KeelFirewallTest {
    IVm private constant VM = IVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    event Measured(uint256 gasUsed);

    KeelFirewall private vault;

    receive() external payable {}

    function setUp() public {
        VM.warp(uint256(ParityVector.START) / 1000);
        vault = new KeelFirewall(
            ParityVector.ROOT,
            ParityVector.BENEFICIARY,
            payable(address(this)),
            address(this),
            0
        );
        VM.deal(address(vault), 1 ether);
    }

    function test_boundDigestMatchesChain1() public view {
        bytes32 got = vault.boundDigest(ParityVector.AMOUNT, ParityVector.START, ParityVector.INDEX);
        require(got == ParityVector.DIGEST, "digest");
        require(ParityVector.DIGEST != ParityVector.CARDANO_DIGEST, "chains");
    }

    function test_aikenDemoSignature() public view {
        bytes32 leaf = vault.keyIdFor(ParityVector.DEMO_DIGEST, ParityVector.demoSignature());
        require(leaf == ParityVector.DEMO_KEY_ID, "demo key id");
    }

    function test_recoverSignatureAccepted() public view {
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.proof()
        );
        require(ok, "recover");
    }

    function test_cardanoSignatureRejected() public view {
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.cardanoSignature(),
            ParityVector.proof()
        );
        require(!ok, "replay");
    }

    function test_wrongAmountRejected() public view {
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT + 1,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.proof()
        );
        require(!ok, "amount");
    }

    function test_swappedSiblingRejected() public view {
        bytes32[4] memory bad = ParityVector.proof();
        bad[0] = bytes32(uint256(bad[0]) ^ 1);
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            bad
        );
        require(!ok, "sibling");
    }

    function test_recoverPaysOnce() public {
        uint256 before = address(this).balance;
        uint256 gas = gasleft();
        vault.recover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.proof()
        );
        emit Measured(gas - gasleft());
        require(address(this).balance - before == ParityVector.AMOUNT, "paid");
        require(vault.usedMask() == 1, "mask");
        (bool unused, ) = address(vault).call(
            abi.encodeWithSelector(
                vault.recover.selector,
                ParityVector.AMOUNT,
                ParityVector.START,
                ParityVector.INDEX,
                ParityVector.recoverSignature(),
                ParityVector.proof()
            )
        );
        require(!unused, "second use");
        require(vault.usedMask() == 1, "mask stayed");
    }

    function test_outsideWindow() public {
        VM.warp(uint256(ParityVector.START) / 1000 + 1 hours + 1);
        (bool ok, ) = address(vault).call(
            abi.encodeWithSelector(
                vault.recover.selector,
                ParityVector.AMOUNT,
                ParityVector.START,
                ParityVector.INDEX,
                ParityVector.recoverSignature(),
                ParityVector.proof()
            )
        );
        require(!ok, "window");
        require(vault.usedMask() == 0, "unspent");
    }

    function test_coldVerifierSeam() public {
        vault.setColdVerifier(address(new AcceptAll()));
        uint256 before = address(this).balance;
        vault.recover(ParityVector.AMOUNT, ParityVector.START, ParityVector.INDEX, "", ParityVector.proof());
        require(address(this).balance - before == ParityVector.AMOUNT, "routed");
        require(vault.usedMask() == 1, "mask");
    }

    function test_strangerCannotSwapVerifier() public {
        VM.prank(address(0xBEEF));
        (bool ok, ) = address(vault).call(
            abi.encodeWithSelector(vault.setColdVerifier.selector, address(1))
        );
        require(!ok, "stranger");
        require(vault.coldVerifier() == address(vault), "unchanged");
    }
}
