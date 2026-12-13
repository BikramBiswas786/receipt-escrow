// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

/**
 * @title KeelFirewall
 * @notice EVM sketch of the Cardano treasury firewall. Not deployed. Not audited.
 *
 * This is not the preprod vault, and it does not verify a Cardano signature.
 *
 * The live Cardano script (`on-chain/lib/wots256.ak`) hashes with blake2b-256.
 * Keccak did not fit the Plutus memory cap, so the two verifiers are not
 * interchangeable. The Cardano digest is also different: tag, credential
 * bytes, lovelace, validity start, and leaf index. This contract uses
 * keccak256 because that is the hash the EVM has, and a shorter binding.
 *
 * A Solidity contract is not an EIP-8141 frame transaction. Frames are a
 * protocol feature. This file is a policy sketch a reviewer can read.
 *
 * What it does copy from the Cardano policy:
 * - a hot path that closes after silence
 * - a cold path that burns a 4-leaf index
 * - anyone may submit the cold path (the Cardano sponsor idea)
 *
 * What it does not copy:
 * - blake2b-256
 * - the 67-chain Winternitz check (too heavy, and the hash would still differ)
 * - the height-2 [sibling, uncle] proof in `fewtime.ak`
 * - a real script-credential check (`code.length` is not that)
 */
contract KeelFirewall {
    bytes32 public immutable recoveryRoot;
    address public primarySigner;
    uint256 public silenceDeadline;
    uint8 public usedLeafMask;

    uint256 public constant MAX_HEARTBEAT_EXTENSION = 90 days;

    error AfterSilence();
    error StillSilent();
    error LeafAlreadyUsed();
    error BadProof();
    error NotPrimary();
    error NotAContract();

    constructor(bytes32 root, address signer, uint256 initialSilence) {
        recoveryRoot = root;
        primarySigner = signer;
        silenceDeadline = block.timestamp + initialSilence;
    }

    receive() external payable {}

    function withdrawHot(address payable to, uint256 amount) external {
        if (msg.sender != primarySigner) revert NotPrimary();
        if (block.timestamp >= silenceDeadline) revert AfterSilence();
        (bool ok, ) = to.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function heartbeat(uint256 extension) external {
        if (msg.sender != primarySigner) revert NotPrimary();
        if (block.timestamp >= silenceDeadline) revert AfterSilence();
        require(extension > 0 && extension <= MAX_HEARTBEAT_EXTENSION, "window");
        silenceDeadline = block.timestamp + extension;
    }

    /**
     * @dev Cold path. `leafId` is a keccak id the caller claims is in the tree.
     *      The proof is a standard 2-level bit path, not the Cardano proof.
     *      Paying a contract is a hint, not Cardano's Script credential.
     */
    function recoverAfterSilence(
        uint8 leafIndex,
        bytes32 leafId,
        bytes32[2] calldata branch,
        address payable beneficiary,
        uint256 amount
    ) external {
        if (block.timestamp < silenceDeadline) revert StillSilent();
        if (leafIndex > 3 || (usedLeafMask & uint8(1 << leafIndex)) != 0) revert LeafAlreadyUsed();
        if (beneficiary.code.length == 0) revert NotAContract();
        if (_root(leafId, leafIndex, branch) != recoveryRoot) revert BadProof();

        usedLeafMask |= uint8(1 << leafIndex);
        (bool ok, ) = beneficiary.call{value: amount}("");
        require(ok, "sweep failed");
    }

    function _root(bytes32 leaf, uint8 index, bytes32[2] calldata branch) internal pure returns (bytes32 node) {
        node = leaf;
        for (uint256 depth = 0; depth < 2; depth++) {
            if ((index >> depth) & 1 == 0) {
                node = keccak256(abi.encodePacked(node, branch[depth]));
            } else {
                node = keccak256(abi.encodePacked(branch[depth], node));
            }
        }
    }
}
