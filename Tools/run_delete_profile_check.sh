#!/bin/bash
# Checks what Delete Profile and Reset App remove, on the device and in iCloud, with the app's own source files.
# Needs a booted simulator. Usage: Tools/run_delete_profile_check.sh [simulator id]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${LITMUS_SOURCES:-$ROOT}"
SIM="${1:-booted}"
BUILD="$(mktemp -d "${TMPDIR:-/tmp}/litmus-delete-check.XXXXXX")"
trap 'rm -rf "$BUILD"' EXIT
# The check has its own entry point, and no iCloud account to sign in to: those two lines are changed in copies
sed 's/^@main$//' "$SRC/LitmusApp/App/LitmusApp.swift" > "$BUILD/LitmusApp.swift"
sed 's/FileManager.default.ubiquityIdentityToken != nil/true/' "$SRC/LitmusApp/Curriculum/CloudBackup.swift" > "$BUILD/CloudBackup.swift"
cat > "$BUILD/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>litmus.delete-profile-check</string></dict></plist>
PLIST
FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(find "$SRC/LitmusApp" "$SRC/Shared" -name '*.swift' ! -name LitmusApp.swift ! -name CloudBackup.swift)
xcrun --sdk iphonesimulator swiftc -swift-version 5 -Onone -default-isolation MainActor -module-name DeleteProfileCheck -D DEBUG \
  -suppress-warnings -target arm64-apple-ios18.0-simulator "${FILES[@]}" "$BUILD/LitmusApp.swift" "$BUILD/CloudBackup.swift" \
  "$ROOT/Tools/DeleteProfileCheck/FakeCloud.swift" "$ROOT/Tools/DeleteProfileCheck/main.swift" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$BUILD/Info.plist" -o "$BUILD/check"
status=0
for mode in others first-in-use; do
  mkdir -p "$BUILD/$mode/Library/Application Support"
  echo "== $mode"
  SIMCTL_CHILD_CFFIXED_USER_HOME="$BUILD/$mode" xcrun simctl spawn "$SIM" "$BUILD/check" "$mode" > "$BUILD/$mode.log" 2>&1 || status=1
  grep -E '^(ok|FAIL|PASS|     )|[Ff]atal|rror:' "$BUILD/$mode.log" || status=1
done
exit $status
