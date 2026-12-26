#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/build/English.app"
MACOS_BIN="$APP_BUNDLE/Contents/MacOS/English"
RES_DIR="$APP_BUNDLE/Contents/Resources"
ICON_SRC="$ROOT_DIR/EnglishApp/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-Light.png"
PLUGIN_DIR="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$RES_DIR/SampleBundles"

echo "[1/3] Compiling native macOS arm64 binary (English v1.5.0 Build 19)..."
SDK_PATH="$(xcrun --show-sdk-path)"
SWIFT_FILES=()
while IFS= read -r -d '' file; do
  SWIFT_FILES+=("$file")
done < <(find "$ROOT_DIR/EnglishApp" -name "*.swift" -print0)

PLUGIN_ARGS=()
if [ -d "$PLUGIN_DIR" ]; then
  PLUGIN_ARGS=(-plugin-path "$PLUGIN_DIR")
fi

swiftc \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx15.0 \
  "${PLUGIN_ARGS[@]}" \
  -O \
  -parse-as-library \
  "${SWIFT_FILES[@]}" \
  -framework SwiftUI \
  -framework AppKit \
  -framework AVFoundation \
  -framework CoreMedia \
  -framework MediaPlayer \
  -framework Speech \
  -framework CoreSpotlight \
  -framework AppIntents \
  -framework Combine \
  -framework NaturalLanguage \
  -framework UniformTypeIdentifiers \
  -lsqlite3 \
  -o "$MACOS_BIN"

echo "[2/3] Packaging SampleBundles + local UserPacks/Figures/Audio (if present) & generating AppIcon.icns..."
cp "$ROOT_DIR"/EnglishApp/Resources/SampleBundles/*.json "$RES_DIR/SampleBundles/"
cp "$ROOT_DIR"/EnglishApp/Resources/SampleBundles/*.sqlite "$RES_DIR/SampleBundles/"
if [ -d "$ROOT_DIR/EnglishApp/Resources/SampleBundles/ExamFigures" ]; then
  cp -R "$ROOT_DIR/EnglishApp/Resources/SampleBundles/ExamFigures" "$RES_DIR/SampleBundles/"
fi
if [ -d "$ROOT_DIR/UserPacks" ]; then
  cp "$ROOT_DIR"/UserPacks/*.json "$RES_DIR/SampleBundles/" 2>/dev/null || true
  if [ -d "$ROOT_DIR/UserPacks/Figures" ]; then
    mkdir -p "$RES_DIR/SampleBundles/ExamFigures"
    cp "$ROOT_DIR"/UserPacks/Figures/* "$RES_DIR/SampleBundles/ExamFigures/" 2>/dev/null || true
  fi
  if [ -d "$ROOT_DIR/UserPacks/Audio" ]; then
    mkdir -p "$RES_DIR/SampleBundles/ExamAudio"
    cp "$ROOT_DIR"/UserPacks/Audio/* "$RES_DIR/SampleBundles/ExamAudio/" 2>/dev/null || true
  fi
fi

if [ -f "$ICON_SRC" ]; then
  python3 - "$ICON_SRC" "$RES_DIR/AppIcon.icns" << 'ICNSEOF'
import struct, sys
png = open(sys.argv[1], "rb").read()
chunk = b"ic10" + struct.pack(">I", 8 + len(png)) + png
icns = b"icns" + struct.pack(">I", 8 + len(chunk)) + chunk
open(sys.argv[2], "wb").write(icns)
ICNSEOF
fi

cat << 'EOF' > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>English</string>
    <key>CFBundleExecutable</key>
    <string>English</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.anymoice.english</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>English</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.5.0</string>
    <key>CFBundleVersion</key>
    <string>19</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.education</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>用于雅思口语真题本地计时录音与自我回放复盘（录音仅保存在本机）。</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>用于雅思口语录音本地离线语音转写、语速 WPM 与口头禅诊断（数据不出本机）。</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.anymoice.english</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>english</string>
            </array>
        </dict>
    </array>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

plutil -lint "$APP_BUNDLE/Contents/Info.plist"
echo "[3/3] BUILD SUCCEEDED -> $APP_BUNDLE"
