#!/bin/bash
# Usage: Tools/short_cards/reword.sh [out.json] [count]   turns copied card lines into fact points. Needs Apple Intelligence.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUILD="${TMPDIR:-/tmp}/litmus-reword-cards"; mkdir -p "$BUILD/src"
cp "$ROOT/Tools/short_cards/reword.swift" "$BUILD/src/main.swift"
xcrun swiftc -swift-version 5 -default-isolation MainActor -module-name Reword -target arm64-apple-macos26.0 \
  "$ROOT/LitmusApp/Curriculum/CompiledCurriculum.swift" "$ROOT/LitmusApp/Curriculum/CompiledCurriculumStore.swift" \
  "$ROOT/LitmusApp/Flashcards/OnDeviceFlashcardGenerator.swift" "$ROOT/LitmusApp/Flashcards/ShortCards.swift" \
  "$BUILD/src/main.swift" -o "$BUILD/reword"
"$BUILD/reword" "$ROOT" "${1:-}" "${2:-}"
