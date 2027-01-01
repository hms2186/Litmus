#!/bin/bash
# Builds and runs the Milestone 5 tests (re-grade, cleanup, review cards, drift) against the app's own files.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${TMPDIR:-/tmp}/litmus-maintenance-tests"
mkdir -p "$BUILD"
xcrun swiftc -swift-version 5 -default-isolation MainActor -module-name MaintenanceTests \
  -target arm64-apple-macos26.0 \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculum.swift" \
  "$ROOT/LitmusApp/Grading/RuleEngine.swift" "$ROOT/LitmusApp/Grading/RubricMatrix.swift" \
  "$ROOT/LitmusApp/Grading/Graders.swift" "$ROOT/LitmusApp/Grading/TranscriptCleaner.swift" "$ROOT/LitmusApp/Grading/SpeechNormalizer.swift" \
  "$ROOT/LitmusApp/Grading/GradingCoordinator.swift" \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculumStore.swift" \
  "$ROOT/LitmusApp/Curriculum/ProgressStore.swift" \
  "$ROOT/Tools/TestSupport/CloudBackupStub.swift" \
  "$ROOT/LitmusApp/Grading/DriftCheck.swift" \
  "$ROOT/Tools/MaintenanceTests/main.swift" \
  -o "$BUILD/maintenance-tests"
"$BUILD/maintenance-tests" "$ROOT"
