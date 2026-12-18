# Public operation

Two commands. Both refuse a host that cannot enter a second Unix user. The sandbox that built these repos is such a host. A normal Ubuntu root, including `ubuntu-latest`, is not.

```bash
# receipt-escrow, after: sudo apt-get install -y softhsm2 opensc openssl
sudo node off-chain/scripts/hsm-public.mjs
```

The signer user holds the PIN and the SoftHSM token. The application user is started with the socket path only. One connection can ask for more than one Ed25519 signature. The signer does not close it between them. It cannot read the PIN. An export request is refused.

```bash
# qvitrn-mode1, after npm ci
sudo node scripts/committee/public-seats.mjs
```

Three system users each keep a Schnorr signing key. The clerk assembles the verifying keys and the proofs. The clerk cannot open the key files. One user is refused.

SoftHSM is a software token. `KEEL_HSM_CLASS=hardware` refuses it. Three people do not share a machine: each runs `node scripts/committee/hold-seat.mjs`, and the coordinator assembles only the tickets. See [LAUNCH.md](LAUNCH.md). These users are accounts on one machine when you run the public commands above. That is not three people and not a FIPS 140-3 certificate. The historical hybrid-7 keys are unchanged. Not mainnet.
