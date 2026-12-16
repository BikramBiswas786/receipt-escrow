// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./KeelFirewall.sol";
import "./KeccakWotsVerifier.sol";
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

/// @notice Signs one keccak256 Winternitz key and checks it through coldVerifier.
contract KeccakWotsVerifierTest {
    IVm private constant VM = IVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    event Measured(string label, uint256 gasUsed);

    bytes28 private constant CRED = bytes28(uint224(1));
    uint64 private constant AMOUNT = 1_000_000;
    uint64 private constant START = 1_700_000_000_000;
    uint8 private constant INDEX = 0;

    function setUp() public {
        VM.warp(uint256(START) / 1000);
    }

    function _secret(uint256 i) private pure returns (bytes32) {
        return keccak256(abi.encodePacked("keel-keccak-wots", uint8(i)));
    }

    function _step(bytes32 cur, uint256 n) private pure returns (bytes32) {
        for (uint256 k = 0; k < n; k++) cur = keccak256(abi.encodePacked(cur));
        return cur;
    }

    function _nibble(bytes32 message, uint256 index) private pure returns (uint256) {
        uint8 b = uint8(message[index / 2]);
        return index % 2 == 0 ? b >> 4 : b & 0x0f;
    }

    function _write(bytes memory buf, uint256 index, bytes32 word) private pure {
        assembly {
            mstore(add(add(buf, 32), mul(index, 32)), word)
        }
    }

    function _sign(bytes32 message) private pure returns (bytes memory signature) {
        signature = new bytes(2144);
        uint256 sum;
        for (uint256 i = 0; i < 64; i++) {
            uint256 digit = _nibble(message, i);
            sum += 15 - digit;
            _write(signature, i, _step(_secret(i), digit));
        }
        _write(signature, 64, _step(_secret(64), sum / 256));
        _write(signature, 65, _step(_secret(65), (sum / 16) % 16));
        _write(signature, 66, _step(_secret(66), sum % 16));
    }

    function _verifier(bytes32 message, bytes memory signature)
        private
        returns (KeccakWotsVerifier live, bytes32[4] memory proof)
    {
        proof[0] = bytes32(uint256(1));
        proof[1] = bytes32(uint256(2));
        proof[2] = bytes32(uint256(3));
        proof[3] = bytes32(uint256(4));
        KeccakWotsVerifier probe = new KeccakWotsVerifier(bytes32(0), CRED);
        bytes32 id = probe.keyIdFor(message, signature);
        bytes32 root = probe.openedRoot(id, INDEX, proof);
        live = new KeccakWotsVerifier(root, CRED);
    }

    function test_keccakRecoverAccepted() public {
        bytes32 message = keccak256(abi.encodePacked(hex"000101", CRED, AMOUNT, START, INDEX));
        bytes memory signature = _sign(message);
        (KeccakWotsVerifier live, bytes32[4] memory proof) = _verifier(message, signature);
        require(live.boundDigest(AMOUNT, START, INDEX) == message, "digest");
        uint256 gas = gasleft();
        bool ok = live.verifyRecover(AMOUNT, START, INDEX, signature, proof);
        emit Measured("keccak-verify", gas - gasleft());
        require(ok, "accept");
    }

    function test_keccakRejectsWrongAmount() public {
        bytes32 message = keccak256(abi.encodePacked(hex"000101", CRED, AMOUNT, START, INDEX));
        bytes memory signature = _sign(message);
        (KeccakWotsVerifier live, bytes32[4] memory proof) = _verifier(message, signature);
        require(!live.verifyRecover(AMOUNT + 1, START, INDEX, signature, proof), "amount");
    }

    function test_keccakRejectsBlakeSignature() public {
        (KeccakWotsVerifier live, bytes32[4] memory proof) = _verifier(
            keccak256(abi.encodePacked(hex"000101", CRED, AMOUNT, START, INDEX)),
            _sign(keccak256(abi.encodePacked(hex"000101", CRED, AMOUNT, START, INDEX)))
        );
        require(
            !live.verifyRecover(AMOUNT, START, INDEX, ParityVector.recoverSignature(), proof),
            "blake"
        );
    }

    function test_firewallRoutesKeccakVerifier() public {
        bytes32 message = keccak256(abi.encodePacked(hex"000101", CRED, AMOUNT, START, INDEX));
        bytes memory signature = _sign(message);
        (KeccakWotsVerifier live, bytes32[4] memory proof) = _verifier(message, signature);
        KeelFirewall vault = new KeelFirewall(bytes32(uint256(9)), CRED, payable(address(this)), address(this), 0);
        VM.deal(address(vault), 1 ether);
        vault.setColdVerifier(address(live));
        uint256 before = address(this).balance;
        uint256 gas = gasleft();
        vault.recover(AMOUNT, START, INDEX, signature, proof);
        emit Measured("keccak-recover", gas - gasleft());
        require(address(this).balance - before == AMOUNT, "paid");
        require(vault.usedMask() == 1, "mask");
        (bool again, ) = address(vault).call(
            abi.encodeWithSelector(vault.recover.selector, AMOUNT, START, INDEX, signature, proof)
        );
        require(!again, "second");
    }

    receive() external payable {}
}
