# Midnight sketch

`keel_heartbeat.compact` is a design sketch. It has not been compiled, and it is not deployed on Midnight.

The idea is a private heartbeat: the Cardano datum publishes `silent_after`, so an observer can see when the hot path closes. A Midnight circuit could prove liveness without publishing that timer. This file does not do that on a chain. It does not talk to Nightstream, and it does not sync a leaf mask with Cardano or Ethereum.

Nightstream, as of December 2026, is Midnight's post-quantum proving research. It is not a Keel integration.
