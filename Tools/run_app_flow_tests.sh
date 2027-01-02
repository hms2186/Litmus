#!/bin/bash
# Builds and runs the Milestone 4 app-flow tests against the app's own source files.
# Usage: Tools/run_app_flow_tests.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${TMPDIR:-/tmp}/litmus-app-flow-tests"
mkdir -p "$BUILD"
xcrun swiftc -swift-version 5 -default-isolation MainActor -module-name AppFlowTests \
  -target arm64-apple-macos26.0 \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculum.swift" \
  "$ROOT/LitmusApp/Grading/RuleEngine.swift" "$ROOT/LitmusApp/Grading/RubricMatrix.swift" \
  "$ROOT/LitmusApp/Grading/Graders.swift" \
  "$ROOT/LitmusApp/Grading/GradingCoordinator.swift" \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculumStore.swift" \
  "$ROOT/LitmusApp/Grading/AttemptMachine.swift" "$ROOT/LitmusApp/Grading/TranscriptCleaner.swift" \
  "$ROOT/LitmusApp/Explain/FeedbackPhrasing.swift" \
  "$ROOT/LitmusApp/Explain/DebriefComposer.swift" \
  "$ROOT/LitmusApp/Curriculum/ProgressStore.swift" \
  "$ROOT/LitmusApp/Timer/ReminderSchedule.swift" \
  "$ROOT/Tools/TestSupport/CloudBackupStub.swift" \
  "$ROOT/Tools/AppFlowTests/main.swift" \
  -o "$BUILD/app-flow-tests"
"$BUILD/app-flow-tests" "$ROOT/LitmusApp/Compiled"
