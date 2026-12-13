# Pitch: Migration Seal

## The product

A desk that locks a payment until a date, and keeps the claim tied to a hash instead of today's signature key.

A treasury, a grant programme, or a payroll can lock ADA (or a token, in a later cut) at the seal address. The beneficiary can take it after the date with their current Cardano key. If the chain later accepts a new signature scheme, the same lock is still claimable by opening the Keccak commitment. Nothing is re-issued.

## Who pays

The locker pays a fee at lock time. A 0.5% desk fee on locked value, with a 2 ADA floor, is the first price. A 50,000 ADA payroll lock is 250 ADA. Ten of those a month is 2,500 ADA, before any enterprise retainer.

The retainer is the second line. A company that wants the hash-lock path documented for its own auditor pays a setup fee. The script is the same. The work is the parameter, the datum, and the evidence pack.

## Why this and not another vesting contract

Vesting on Cardano already exists. Those locks name a verification-key hash. A signature migration makes that name the wrong name. This lock names a commitment. The current key is a convenience path, not the identity.

## What is live

On Cardano preprod: the validator, the reference script, and a locked output with the inline datum. Twelve on-chain checks pass, including the four refusal cases. The page reads the lock from the public Koios API. No key is required to look.

## What this is not

Not a lattice verifier. Not a claim that Cardano itself is post-quantum. Not mainnet. The fee model is the business; the preprod lock is the proof the business can run.
