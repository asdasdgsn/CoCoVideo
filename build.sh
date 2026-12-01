#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${FFMPEG_BINARY:?请设置 FFMPEG_BINARY 为独立 FFmpeg 可执行文件路径}"
APP="${APP_OUTPUT:-./CoCoVideo.app}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc -O -target arm64-apple-macosx14.0 Main.swift GIFImport.swift CorridorInstaller.swift ScrubDecoder.swift CatGaze.swift HeaderVideo.swift Views.swift TimelineView.swift ExportRecovery.swift ExportSize.swift Matting.swift MovieSave.swift ImageSampler.swift -o "$APP/Contents/MacOS/GreenStudio" -framework SwiftUI -framework AVKit
xcrun swiftc -O -target arm64-apple-macosx14.0 Matting.swift ScreenField.swift EffectReference.swift AIWorker.swift -o "$APP/Contents/Resources/AIWorker" -framework Vision -framework AVFoundation -framework AppKit
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 CorridorEncoder.swift -o "$APP/Contents/Resources/CorridorEncoder" -framework AVFoundation
cp CorridorKey-Licensing.md "$APP/Contents/Resources/CorridorKey-Licensing.md"
cp ModelDownload.py "$APP/Contents/Resources/ModelDownload.py"
cp CorridorBridge.py "$APP/Contents/Resources/CorridorBridge.py"
cp "$FFMPEG_BINARY" "$APP/Contents/Resources/ffmpeg"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources/zh-Hans.lproj"
cp Resources/zh-Hans.lproj/InfoPlist.strings "$APP/Contents/Resources/zh-Hans.lproj/InfoPlist.strings"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon-Dock-v086.icns"
rm -f "$APP/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon-Dock.icns"
cp Assets/HeaderCat.mov "$APP/Contents/Resources/HeaderCat.mov"
cp Assets/AppIcon.png "$APP/Contents/Resources/AppIcon.png"
"$FFMPEG_BINARY" -L > "$APP/Contents/Resources/FFmpeg-license.txt" 2>&1
chmod +x "$APP/Contents/Resources/ffmpeg"
xattr -cr "$APP"
codesign --force --sign - "$APP/Contents/Resources/AIWorker"
codesign --force --sign - "$APP/Contents/Resources/CorridorEncoder"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
