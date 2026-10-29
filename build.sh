#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p /tmp/learning-notes-release
swiftc -O -parse-as-library -target arm64-apple-macos13.0 -module-cache-path /tmp/learning-notes-clang Sources/*.swift -o /tmp/learning-notes-release/LearningNotes
APP="$PWD/dist/灯仔.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp /tmp/learning-notes-release/LearningNotes "$APP/Contents/MacOS/LearningNotes"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LearningNotes</string>
<key>CFBundleIdentifier</key><string>local.dali.dengzai</string>
<key>CFBundleName</key><string>灯仔</string>
<key>CFBundleDisplayName</key><string>灯仔</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 dali</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
if [[ -f Resources/AppIcon.icns ]]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi
# Reuse Sidebrain's stable local signing identity when available.
LOCAL_IDENTITY="$(security find-identity -p codesigning 2>/dev/null | awk '/"Sidebrain Local Signing"/ {print $2; exit}')"
SIGNING_IDENTITY="${DENGZAI_SIGNING_IDENTITY:-${LOCAL_IDENTITY:--}}"
codesign --force --options runtime --sign "$SIGNING_IDENTITY" "$APP"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "灯仔：当前无固定签名证书，使用临时签名。" >&2
fi
echo "$APP"
