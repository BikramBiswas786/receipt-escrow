# Pitch

## One sentence

Keel locks a payment until a date, and the claim is a hash, so a later signature scheme does not force the payment to be re-issued.

## Who has the problem

A treasury, a grant programme, or a payroll that already vests on Cardano. Those locks name a verification-key hash. The key scheme on Cardano is Ed25519. When the ledger accepts a different scheme, every lock that names the old key is the wrong name. Re-issuing them is a migration project, not a parameter change.

Keel names a Keccak-256 commitment. The current key is a convenience path (`ByKey`). The commitment is the identity (`ByPreimage`). The value stays where it was locked.

## Price

The locker pays 0.5% when the lock is created, with a 2 ADA floor.

| Locked | Fee |
| --- | --- |
| 2,000 ADA | 10 ADA |
| 50,000 ADA | 250 ADA |
| 1,000,000 ADA | 5,000 ADA |

Ten payroll locks of 50,000 ADA in a month are 2,500 ADA, before any retainer. The retainer is the second line: parameter, datum, and an evidence file shaped like `evidence/preprod-keel.json`, for the customer's own reviewer. The script does not change between customers. The authorizer parameter does.

## Why a customer would pay before a signature migration exists

The lock is useful on the day it is created. It is a deadline lock with a beneficiary, which a payroll already buys. The hash is the option on the migration. They are not paying for a lattice verifier. They are paying to not name a key that a later scheme will retire.

## What is live, and what is not

Live on Cardano preprod: the validator, a reference script, a 5 tADA demonstration output, and a 20 tADA output closed until 27 Dec 2026 whose preimage is not published. Sixteen on-chain checks, nine of them the spec rules.

Not live: mainnet, an external audit, a lattice check, a phone wallet, partial withdraws. Those are the production scope, not this submission.
