#!/bin/bash
# Builds and runs the RuleEngine tests against the app's own engine source files.
# Usage: Tools/run_engine_tests.sh   (compile the curriculum first: python3 -I Tools/compile_curriculum.py)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${TMPDIR:-/tmp}/litmus-engine-tests"
mkdir -p "$BUILD"
xcrun swiftc -O -swift-version 5 -default-isolation MainActor -module-name EngineTests \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculum.swift" \
  "$ROOT/LitmusApp/Grading/RuleEngine.swift" \
  "$ROOT/Tools/EngineTests/main.swift" \
  -o "$BUILD/engine-tests"
# Four quarters of the concepts side by side; every one must pass
pids=()
for part in 1 2 3 4; do "$BUILD/engine-tests" "$ROOT/LitmusApp/Compiled" $part 4 > "$BUILD/part$part.txt" 2>&1 & pids+=($!); done
failed=0
for index in 0 1 2 3; do wait "${pids[$index]}" || failed=1; done
for part in 1 2 3 4; do echo "-- quarter $part"; cat "$BUILD/part$part.txt"; done
exit $failed
