#!/bin/bash
# Runs the standing held-out benchmark (Tools/model_experiments/heldout_set.json) on the real on-device model,
# in the shipped configuration (phrasing rules on), against the current working tree. Needs a Mac with Apple Intelligence.
# Takes about 35 minutes. Run it alone: never two model runs at once.
# Usage: Tools/run_benchmark.sh OUT.jsonl [BASELINE.jsonl]
#        (afterwards: python3 -I Tools/benchmark_summary.py OUT.jsonl [BASELINE.jsonl])
# Compile the curriculum first when chapter files changed: python3 -I Tools/compile_curriculum.py
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: Tools/run_benchmark.sh OUT.jsonl [BASELINE.jsonl]}"
rm -f "$OUT"
cd "$ROOT"
PHRASING=1 GENERATED=1 STRESS_SET=Tools/model_experiments/heldout_set.json STRESS_OUT="$OUT" Tools/model_experiments/run.sh stress
python3 -I Tools/benchmark_summary.py "$OUT" ${2:+"$2"}
