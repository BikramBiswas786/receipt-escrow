# Continuity lock — what the papers say, and what is still live

The live continuity script opens with values that are already in the evidence folder. That is an access-control hole, not a missing lattice signature.

## What the research says

- RFC 8391 (XMSS) and the WOTS+ construction it uses: a hash one-time key is safe only if the secret is revealed once, at spend time, and the public key was committed before that. Publishing the secret early makes the signature forgeable by anyone.
- NIST SP 800-208 and FIPS 205 (SLH-DSA): the post-quantum property comes from the hash, not from an elliptic curve. Neither standard upgrades a script that is already live.
- Cardano CIP-0206 proposes ML-DSA and SLH-DSA verification. It is not live. Compact has no lattice verify and no blake2b opcode.
- A contract cannot be upgraded in place on Cardano. The next validator is a new script hash.

## What the next source does

`on-chain/validators/continuity_owned.ak` names one vault, requires the owner signature, and pays that owner or returns the same datum. `continuity.ak` was not edited, so the live script hash is unchanged.

## What was not done

The live outputs were not moved. Spending them needs the owner key and a destination. Those are not in git, and the published preimages mean anyone can open the live script. Moving them from this environment without that key would be guessing at funds that are not ours to sweep.

The next lock is the paper-backed fix. It is not deployed.
