#!/bin/bash
# Measures the drift-check baseline with the real on-device model and writes it into LitmusApp/Resources/Evaluation/drift_set.json.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${TMPDIR:-/tmp}/litmus-drift-baseline"
mkdir -p "$BUILD"
xcrun swiftc -swift-version 5 -default-isolation MainActor -module-name DriftBaseline \
  -target arm64-apple-macos26.0 \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculum.swift" \
  "$ROOT/LitmusApp/Grading/RuleEngine.swift" "$ROOT/LitmusApp/Grading/RubricMatrix.swift" \
  "$ROOT/LitmusApp/Grading/Graders.swift" "$ROOT/LitmusApp/Grading/TranscriptCleaner.swift" "$ROOT/LitmusApp/Grading/SpeechNormalizer.swift" \
  "$ROOT/LitmusApp/Grading/GradingCoordinator.swift" \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculumStore.swift" \
  "$ROOT/LitmusApp/Grading/DriftCheck.swift" \
  "$ROOT/Tools/DriftBaseline/main.swift" \
  -o "$BUILD/drift-baseline"
"$BUILD/drift-baseline" "$ROOT"
