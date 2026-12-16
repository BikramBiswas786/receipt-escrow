import { blake2b } from "@noble/hashes/blake2";
import { bytesToHex, concatBytes } from "@noble/hashes/utils";

const DIGEST = "faaffac2408b90269b4b997cbaefc5e255271aa2a376858d9242cc0c318f260f";
const TEST_SEEDS = ["officer-a-test", "officer-b-test", "officer-c-test"];

function tip(seed) {
  return blake2b(Buffer.from(`${seed}:${DIGEST}`), { dkLen: 32 });
}

const tips = TEST_SEEDS.map(tip);
const root = blake2b(concatBytes(...tips), { dkLen: 32 });
const partials = [
  { officer: 0, tip: bytesToHex(tips[0]) },
  { officer: 1, tip: bytesToHex(tips[1]) },
];

const ceremony = {
  digest: DIGEST,
  officers: 3,
  threshold: 2,
  root: bytesToHex(root),
  partials,
  seeds: "not printed",
};
console.log(JSON.stringify(ceremony, null, 2));
