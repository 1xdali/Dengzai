#!/bin/zsh
set -eu
cd "${0:A:h}"
[[ $# == 0 ]] || { echo '用法：zsh build.sh' >&2; exit 2; }
FINAL_APP="$PWD/dist/灯仔.app"
mkdir -p .build/release dist
stage=$(mktemp -d "$PWD/.build/app-stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
APP="$stage/灯仔.app"
EXECUTABLE="Dengzai"
source tools/release-defaults.env
VERSION="${DENGZAI_VERSION:-$DEFAULT_DENGZAI_VERSION}"
BUILD_NUMBER="${DENGZAI_BUILD_NUMBER:-$DEFAULT_DENGZAI_BUILD_NUMBER}"
[[ "$VERSION" =~ '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*))?$' && "$BUILD_NUMBER" =~ '^[1-9][0-9]*$' ]] || { echo 'Invalid app version or build number' >&2; exit 2; }
FEED_URL="${DENGZAI_UPDATE_FEED_URL:-}"
UPDATE_KEY="${DENGZAI_UPDATE_PUBLIC_KEY:-}"
SPARKLE_SDK=""
SWIFT_FLAGS=()
if [[ -n "$FEED_URL" ]]; then
    python3 - "$FEED_URL" "$UPDATE_KEY" <<'PY'
import base64, binascii, sys
from urllib.parse import urlsplit
url = urlsplit(sys.argv[1])
try:
    valid_key = len(base64.b64decode(sys.argv[2], validate=True)) == 32
except binascii.Error:
    valid_key = False
if not ((url.scheme == 'https' or (url.scheme == 'http' and url.hostname == '127.0.0.1'))
        and url.hostname and not url.username and not url.password and not url.fragment and valid_key):
    sys.exit('An HTTPS feed and a Sparkle Ed25519 public key are required')
PY
    SPARKLE_SDK="$(zsh tools/fetch-sparkle.sh)"
    SWIFT_FLAGS+=(-F "$SPARKLE_SDK" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
fi
APP_SOURCES=(Sources/**/*.swift)
APP_SOURCES=("${(@)APP_SOURCES:#Sources/Integrations/Exchange/ForeignExchangeFallback.swift}")
swiftc -Osize -whole-module-optimization -parse-as-library -target arm64-apple-macos13.0 -module-cache-path .build/clang -Xlinker -dead_strip "${SWIFT_FLAGS[@]}" "${APP_SOURCES[@]}" -o ".build/release/$EXECUTABLE"
# Strip release-only symbols before packaging/signing. Runtime metadata is retained.
xcrun strip -S -x ".build/release/$EXECUTABLE" 2> .build/release/strip.log
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.dali.dengzai</string>
<key>CFBundleName</key><string>灯仔</string>
<key>CFBundleDisplayName</key><string>灯仔</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 dali</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleLocalizations</key>
<array>
<string>zh-Hans</string>
<string>zh-Hant</string>
<string>en</string>
</array>
<key>LSHasLocalizedDisplayName</key><true/>
<key>NSAppleEventsUsageDescription</key><string>灯仔需要控制 Apple Music 与 Apple 备忘录，以显示音乐信息及保存笔记。</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
INFO="$APP/Contents/Info.plist"
plutil -insert CFBundleExecutable -string "$EXECUTABLE" "$INFO"
plutil -insert CFBundleShortVersionString -string "$VERSION" "$INFO"
plutil -insert CFBundleVersion -string "$BUILD_NUMBER" "$INFO"
rm -rf "$APP/Contents/Frameworks/Sparkle.framework"
if [[ -n "$SPARKLE_SDK" ]]; then
    mkdir -p "$APP/Contents/Frameworks"
    ditto "$SPARKLE_SDK/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
    plutil -insert SUFeedURL -string "$FEED_URL" "$INFO"
    plutil -insert SUPublicEDKey -string "$UPDATE_KEY" "$INFO"
    plutil -insert SUEnableAutomaticChecks -bool false "$INFO"
    plutil -insert SUAllowsAutomaticUpdates -bool false "$INFO"
    plutil -insert SUVerifyUpdateBeforeExtraction -bool true "$INFO"
    plutil -insert SURequireSignedFeed -bool true "$INFO"
fi
if [[ -f Resources/AppIcon.icns ]]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi
mkdir -p "$APP/Contents/Resources/AppIcons"
cp Resources/AppIcons/*.png "$APP/Contents/Resources/AppIcons/"
cp Resources/HissoryBlackHole.jpg "$APP/Contents/Resources/"
rm -rf "$APP/Contents/Resources/Plugins"
rm -f "$APP/Contents/Resources/PluginCatalog.json"
zsh tools/build-plugins.sh
cp .build/plugins/PluginCatalog.json "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/Plugins"
python3 - "$APP/Contents/Resources/Plugins" <<'PY'
import json, shutil, sys
from pathlib import Path

destination = Path(sys.argv[1])
for entry in json.loads(Path('.build/plugins/PluginCatalog.json').read_text()):
    name = f"{entry['id']}-{entry['version']}.dzplugin"
    shutil.copyfile(Path('.build/plugins/packages') / name, destination / name)
PY
# Replace rather than merge: a removed font must not survive from a previous build.
rm -rf "$APP/Contents/Resources/Fonts"
ditto Resources/Fonts "$APP/Contents/Resources/Fonts"
if [[ -d Resources/Localizations ]]; then
    for lproj in Resources/Localizations/*.lproj(N); do
        ditto "$lproj" "$APP/Contents/Resources/${lproj:t}"
    done
fi
ditto Resources/MarketIcons "$APP/Contents/Resources/MarketIcons"
ditto Resources/NoteServiceIcons "$APP/Contents/Resources/NoteServiceIcons"
rm -rf "$APP/Contents/Resources/WaterDropPlanet"
ditto Resources/WaterDropPlanet "$APP/Contents/Resources/WaterDropPlanet"
rm -rf "$APP/Contents/Resources/WaterDropPlanet/Sources"
rm -rf "$APP/Contents/Resources/AmbientLight"
if [[ -d Resources/AmbientLight ]]; then ditto Resources/AmbientLight "$APP/Contents/Resources/AmbientLight"; fi
rm -rf "$APP/Contents/Resources/Themes"
for theme in Shinchan Tiga IronMan Wukong Batman; do
    if [[ -d "Resources/Themes/$theme" ]]; then ditto "Resources/Themes/$theme" "$APP/Contents/Resources/Themes/$theme"; fi
done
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
RUNTIME=(--options runtime)
if [[ -n "$SPARKLE_SDK" ]]; then
    if [[ -n "$NOTARY_PROFILE" ]]; then
        framework="$APP/Contents/Frameworks/Sparkle.framework/Versions/Current"
        for component in "$framework"/XPCServices/*.xpc(N) "$framework"/Autoupdate "$framework"/Updater.app "$framework"; do
            codesign --force --preserve-metadata=entitlements --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$component"
        done
    else
        # A locally signed host has no Apple Team ID to satisfy library validation.
        RUNTIME=()
    fi
fi
codesign --force --entitlements Resources/Automation.entitlements "${RUNTIME[@]}" "${TIMESTAMP[@]}" --sign "$SIGNING_IDENTITY" "$APP"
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
# Keep the last successful build until the replacement is signed and verified.
codesign --verify --deep --strict "$APP"
if [[ -e "$FINAL_APP" ]]; then mv "$FINAL_APP" "$stage/previous.app"; fi
if ! mv "$APP" "$FINAL_APP"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$FINAL_APP"; fi
    exit 1
fi
echo "$FINAL_APP"
