#!/bin/zsh
set -eu
cd "${0:A:h}"
PACKAGE_MODE="${1:---with-plugins}"
case "$PACKAGE_MODE" in
    --with-plugins) APP="$PWD/dist/灯仔.app" ;;
    --without-plugins) APP="$PWD/dist/base/灯仔.app" ;;
    *) echo "用法：zsh build.sh [--with-plugins | --without-plugins]" >&2; exit 2 ;;
esac
mkdir -p .build/release
APP_SOURCES=(Sources/**/*.swift)
APP_SOURCES=("${(@)APP_SOURCES:#Sources/Integrations/Exchange/ForeignExchangeFallback.swift}")
swiftc -O -parse-as-library -target arm64-apple-macos13.0 -module-cache-path .build/clang "${APP_SOURCES[@]}" -o .build/release/LearningNotes
# Strip release-only symbols before packaging/signing. Runtime metadata is retained.
xcrun strip -S -x .build/release/LearningNotes 2> .build/release/strip.log
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/LearningNotes "$APP/Contents/MacOS/LearningNotes"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LearningNotes</string>
<key>CFBundleIdentifier</key><string>local.dali.dengzai</string>
<key>CFBundleName</key><string>灯仔</string>
<key>CFBundleDisplayName</key><string>灯仔</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>6.0.1</string>
<key>CFBundleVersion</key><string>601</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 dali</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>NSAppleEventsUsageDescription</key><string>灯仔需要控制 Apple Music 与 Apple 备忘录，以显示音乐信息及保存笔记。</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
if [[ -f Resources/AppIcon.icns ]]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi
mkdir -p "$APP/Contents/Resources/AppIcons"
cp Resources/AppIcons/*.png "$APP/Contents/Resources/AppIcons/"
cp Resources/HissoryBlackHole.jpg "$APP/Contents/Resources/"
rm -rf "$APP/Contents/Resources/Plugins"
rm -f "$APP/Contents/Resources/PluginCatalog.json"
if [[ "$PACKAGE_MODE" == "--with-plugins" ]]; then
    zsh tools/build-plugins.sh
    cp .build/plugins/PluginCatalog.json "$APP/Contents/Resources/"
    mkdir -p "$APP/Contents/Resources/Plugins"
    python3 - "$APP/Contents/Resources/Plugins" <<'PY'
import json, shutil, sys
from pathlib import Path

destination = Path(sys.argv[1])
for entry in json.loads(Path('.build/plugins/PluginCatalog.json').read_text()):
    name = f"{entry['id']}-{entry['version']}.dzplugin"
    shutil.copyfile(Path('dist/plugins') / name, destination / name)
PY
fi
# Replace rather than merge: a removed font must not survive from a previous build.
rm -rf "$APP/Contents/Resources/Fonts"
ditto Resources/Fonts "$APP/Contents/Resources/Fonts"
ditto Resources/MarketIcons "$APP/Contents/Resources/MarketIcons"
# Reuse Sidebrain's stable local signing identity when available.
LOCAL_IDENTITY="$(security find-identity -p codesigning 2>/dev/null | awk '/"Sidebrain Local Signing"/ {print $2; exit}')"
SIGNING_IDENTITY="${DENGZAI_SIGNING_IDENTITY:-${LOCAL_IDENTITY:--}}"
NOTARY_PROFILE="${DENGZAI_NOTARY_PROFILE:-}"
if [[ -n "$NOTARY_PROFILE" && "$SIGNING_IDENTITY" == "-" ]]; then
    echo "灯仔：公证需要 Developer ID Application 证书，请设置 DENGZAI_SIGNING_IDENTITY。" >&2
    exit 1
fi
# 公证要求带安全时间戳；本地自用签名不需要
TIMESTAMP=()
[[ -n "$NOTARY_PROFILE" ]] && TIMESTAMP=(--timestamp)
codesign --force --entitlements Resources/Automation.entitlements --options runtime "${TIMESTAMP[@]}" --sign "$SIGNING_IDENTITY" "$APP"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "灯仔：当前无固定签名证书，使用临时签名。" >&2
fi
if [[ -n "$NOTARY_PROFILE" ]]; then
    ZIP=".build/灯仔-notarize.zip"
    ditto -c -k --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    echo "灯仔：已公证并装订票据，可分发给其他 Mac。" >&2
fi
echo "$APP"

# Optional styled DMG for distributing to another Mac.
if [[ "${DENGZAI_MAKE_DMG:-}" == "1" ]]; then
    zsh "$PWD/tools/make-dmg.sh" "$APP" "$PACKAGE_MODE"
fi
