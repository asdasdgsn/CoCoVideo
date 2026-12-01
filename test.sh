#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
xcrun swiftc Matting.swift Tests/MattingTests.swift -o "$TEMP_DIR/matte-tests"
"$TEMP_DIR/matte-tests"

xcrun swiftc MovieSave.swift Tests/SaveTests.swift -o "$TEMP_DIR/save-tests"
"$TEMP_DIR/save-tests"

xcrun swiftc Matting.swift ImageSampler.swift Tests/SamplerTests.swift -o "$TEMP_DIR/sampler-tests"
"$TEMP_DIR/sampler-tests"

xcrun swiftc Matting.swift ScreenField.swift Tests/ScreenFieldTests.swift -o "$TEMP_DIR/field-tests"
"$TEMP_DIR/field-tests"

xcrun swiftc Matting.swift Tests/GreenGradeTests.swift -o "$TEMP_DIR/grade-tests"
"$TEMP_DIR/grade-tests"

xcrun swiftc Matting.swift Tests/BottomFadeTests.swift -o "$TEMP_DIR/fade-tests"
"$TEMP_DIR/fade-tests"

xcrun swiftc ExportSize.swift Tests/ExportSizeTests.swift -o "$TEMP_DIR/size-tests"
"$TEMP_DIR/size-tests"

xcrun swiftc Matting.swift ExportRecovery.swift Tests/ExportRecoveryTests.swift -o "$TEMP_DIR/recovery-tests"
"$TEMP_DIR/recovery-tests"

xcrun swiftc Matting.swift Tests/TimelineTests.swift -o "$TEMP_DIR/timeline-tests"
"$TEMP_DIR/timeline-tests"

xcrun swiftc CorridorInstaller.swift Tests/InstallerTests.swift -o "$TEMP_DIR/installer-tests" -framework Metal
"$TEMP_DIR/installer-tests"
