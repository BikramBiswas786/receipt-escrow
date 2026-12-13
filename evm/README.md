# EVM sketch

`KeelFirewall.sol` is not deployed and not audited.

It is not a verifier for the Cardano firewall. The live script hashes with blake2b-256. This file uses keccak256, because that is what the EVM has. A signature from preprod will not verify here, and a signature made for this contract will not verify on Cardano.

It is also not an EIP-8141 frame transaction. Frames are a protocol change. This is a contract a reviewer can read.

The policy it copies is the dead-man shape: a hot path that closes after silence, a 4-leaf used mask, and a cold path anyone can submit. The Winternitz check itself is not in this file. Putting 67 keccak chains in Solidity would still not match the Cardano chains.
