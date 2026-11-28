#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

mode="${1:-open}"
[[ "$mode" == open || "$mode" == verify ]] || { print -u2 'Usage: zsh tools/fitness-preview.sh [open|verify]'; exit 2; }
base="$PWD/.build/previews/fitness-collection"
app="$base/健身收藏预览.app"
verifyApp="$base/健身收藏验收.app"
mkdir -p "$base" .build/clang
[[ -d dist/灯仔.app ]] || zsh build.sh

if pgrep -f -x "$app/Contents/MacOS/Dengzai" >/dev/null; then
    osascript -e 'if application id "local.dali.dengzai.fitness-preview" is running then tell application id "local.dali.dengzai.fitness-preview" to quit'
    for attempt in {1..50}; do
        pgrep -f -x "$app/Contents/MacOS/Dengzai" >/dev/null || break
        sleep .1
    done
    if pgrep -f -x "$app/Contents/MacOS/Dengzai" >/dev/null; then
        print -u2 '健身收藏预览仍在运行，未覆盖正在使用的 App。'
        exit 1
    fi
fi

stage="$(mktemp -d "$base/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
stagedApp="$stage/健身收藏预览.app"
ditto dist/灯仔.app "$stagedApp"
sources=(Sources/**/*.swift)
sources=("${(@)sources:#Sources/Integrations/Exchange/ForeignExchangeFallback.swift}")
swiftc -parse-as-library -whole-module-optimization -D WINDOW_TRANSITION_TEST -D FITNESS_PREVIEW \
    -target arm64-apple-macosx13.0 -module-cache-path .build/clang \
    "${sources[@]}" tools/probes/FitnessCollectionPreview.swift -o "$stagedApp/Contents/MacOS/Dengzai"
info="$stagedApp/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.dali.dengzai.fitness-preview "$info"
plutil -replace CFBundleName -string 健身收藏预览 "$info"
plutil -replace CFBundleDisplayName -string 健身收藏预览 "$info"
plutil -replace LSHasLocalizedDisplayName -bool false "$info"
codesign --force --sign - "$stagedApp"
rm -rf "$app"
mv "$stagedApp" "$app"
if [[ "$mode" == verify ]]; then
    rm -rf "$base/VerificationData"
    rm -rf "$verifyApp"
    ditto "$app" "$verifyApp"
    plutil -replace CFBundleIdentifier -string local.dali.dengzai.fitness-verification "$verifyApp/Contents/Info.plist"
    codesign --force --sign - "$verifyApp"
    "$verifyApp/Contents/MacOS/Dengzai" --verify
    "$verifyApp/Contents/MacOS/Dengzai" --check-relaunch
else
    open "$app"
fi
print -r -- "$app"
