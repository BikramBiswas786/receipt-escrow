# Protocol specification

This folder holds the **specification** of receipt-escrow: what the protocol
does and why it is safe, written as plain text (Markdown) for people to read.
Nothing in it is executed or built.

Use it to design a change before writing validators, and to review changes
against: if the code and the spec disagree, one of them is wrong.

## Conventions

- One document per protocol or feature (e.g. `giftcard.md`). Add new ones next
  to it and list them below.
- Each document describes **actors**, **assets**, **validators** (parameters,
  datum, redeemer, and the rules they enforce), **transactions** (inputs,
  outputs, mint), and the **invariants** the protocol must keep.
- Keep the spec in step with the code: a pull request that changes a validator
  updates its spec in the same change.
- Formal, machine-checked specifications belong to the formal-methods
  component, not here. This folder is the human-readable source of intent.

## Documents

- [`firewall.md`](firewall.md): the dead-man treasury.
- [`cross-chain.md`](cross-chain.md): what Foundry and Midnight actually ran.
- [`grant.md`](grant.md): a note of what is built and what is not. Not a submitted application.
- [`review.md`](review.md): self-review, not an external audit.

Archived scaffold specs: [`../archive/spec/giftcard.md`](../archive/spec/giftcard.md), [`../archive/spec/seal.md`](../archive/spec/seal.md), [`../archive/spec/shield.md`](../archive/spec/shield.md), [`../archive/spec/wots.md`](../archive/spec/wots.md).
