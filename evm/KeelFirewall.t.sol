// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";
import "./ParityVector.sol";

interface IVm {
    function deal(address who, uint256 amount) external;
}

/// @notice Executes a Cardano blake2b Winternitz signature inside the EVM.
contract KeelFirewallTest {
    IVm private constant VM = IVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    KeelFirewall private vault;

    receive() external payable {}

    function setUp() public {
        vault = new KeelFirewall(
            ParityVector.ROOT,
            ParityVector.BENEFICIARY,
            payable(address(this)),
            address(this),
            0
        );
        VM.deal(address(vault), 1 ether);
    }

    function test_boundDigestMatchesCardano() public view {
        bytes32 got = vault.boundDigest(ParityVector.AMOUNT, ParityVector.START, ParityVector.INDEX);
        require(got == ParityVector.DIGEST, "digest");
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
            ParityVector.SIBLING,
            ParityVector.UNCLE
        );
        require(ok, "recover");
    }

    function test_wrongAmountRejected() public view {
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT + 1,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.SIBLING,
            ParityVector.UNCLE
        );
        require(!ok, "amount");
    }

    function test_swappedSiblingRejected() public view {
        bool ok = vault.verifyRecover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.UNCLE,
            ParityVector.SIBLING
        );
        require(!ok, "sibling");
    }

    function test_recoverPaysOnce() public {
        uint256 before = address(this).balance;
        vault.recover(
            ParityVector.AMOUNT,
            ParityVector.START,
            ParityVector.INDEX,
            ParityVector.recoverSignature(),
            ParityVector.SIBLING,
            ParityVector.UNCLE
        );
        require(address(this).balance - before == ParityVector.AMOUNT, "paid");
        require(vault.usedMask() == 1, "mask");
        (bool unused, ) = address(vault).call(
            abi.encodeWithSelector(
                vault.recover.selector,
                ParityVector.AMOUNT,
                ParityVector.START,
                ParityVector.INDEX,
                ParityVector.recoverSignature(),
                ParityVector.SIBLING,
                ParityVector.UNCLE
            )
        );
        require(!unused, "second use");
        require(vault.usedMask() == 1, "mask stayed");
    }
}
