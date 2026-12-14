// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "./Blake2b256.sol";

contract Blake2b256Test {
    function test_empty() public view {
        bytes32 got = Blake2b256.digest("");
        require(
            got == 0x0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8,
            "empty"
        );
    }

    function test_abc() public view {
        bytes32 got = Blake2b256.digest("abc");
        require(
            got == 0xbddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319,
            "abc"
        );
    }

    function test_exactBlock() public view {
        bytes memory block_ = new bytes(128);
        for (uint256 i = 0; i < 128; i++) block_[i] = bytes1(uint8(i));
        bytes32 got = Blake2b256.digest(block_);
        require(
            got == 0xc3582f71ebb2be66fa5dd750f80baae97554f3b015663c8be377cfcb2488c1d1,
            "128"
        );
    }

    function test_twoBlocks() public view {
        bytes memory msg_ = new bytes(200);
        for (uint256 i = 0; i < 200; i++) msg_[i] = 0x61;
        bytes32 got = Blake2b256.digest(msg_);
        require(
            got == 0x6b6e59aaf00eb730cf93de53560846722184bbd92f8368c21ffa95380c2f9fe6,
            "200"
        );
    }

    function test_hash32MatchesDigest() public view {
        bytes32 word = hex"344d28eaa5f80ef5c85878e515b07578b3d14c1408e669ed95e74551aa19f02a";
        require(Blake2b256.hash32(word) == Blake2b256.digest(abi.encodePacked(word)), "hash32");
        bytes32 other = hex"bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319";
        require(Blake2b256.hashPair(word, other) == Blake2b256.digest(abi.encodePacked(word, other)), "pair");
    }
}
