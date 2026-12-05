#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
: "${DENGZAI_VERSION:?}" "${DENGZAI_BUILD_NUMBER:?}" "${DENGZAI_UPDATE_FEED_URL:?}" "${DENGZAI_UPDATE_PUBLIC_KEY:?}" "${DENGZAI_UPDATE_ASSET_BASE:?}" "${DENGZAI_SPARKLE_PRIVATE_KEY:?}"
actual_key=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | swift tools/update-public-key.swift)
[[ "$actual_key" == "$DENGZAI_UPDATE_PUBLIC_KEY" ]] || { echo 'The Sparkle signing key does not match the embedded public key' >&2; exit 1; }
sdk=$(zsh tools/fetch-sparkle.sh)
out="$PWD/.build/publish/v$DENGZAI_VERSION"
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/update-stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
env -u DENGZAI_SPARKLE_PRIVATE_KEY zsh build.sh
app="$PWD/dist/灯仔.app"
codesign --verify --deep --strict "$app"
executable=$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")
[[ $(lipo -archs "$app/Contents/MacOS/$executable") == arm64 ]]
[[ $(plutil -extract SUFeedURL raw "$app/Contents/Info.plist") == "$DENGZAI_UPDATE_FEED_URL" ]]
zip_name="Dengzai-$DENGZAI_VERSION-arm64.zip"
dmg_name="Dengzai-$DENGZAI_VERSION-arm64.dmg"
ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/$zip_name"
signature=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - -p "$stage/$zip_name")
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/$zip_name" "$signature"
python3 tools/generate-appcast.py "$stage/$zip_name" "$stage/appcast.xml" "$signature" \
    "$DENGZAI_UPDATE_ASSET_BASE" "$DENGZAI_VERSION" "$DENGZAI_BUILD_NUMBER"
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - "$stage/appcast.xml"
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/appcast.xml"
mkdir "$stage/image"
ditto "$app" "$stage/image/灯仔.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -srcfolder "$stage/image" -volname 灯仔 -format UDZO -imagekey zlib-level=9 "$stage/$dmg_name"
hdiutil verify "$stage/$dmg_name"
assets=("$zip_name" "$dmg_name" appcast.xml)
(cd "$stage" && shasum -a 256 "${assets[@]}" > SHA256SUMS.txt)
dmg_sha=$(shasum -a 256 "$stage/$dmg_name" | awk '{print $1}')
cask_repo="${DENGZAI_UPDATE_REPOSITORY:-${GITHUB_REPOSITORY:-1xdali/Dengzai}}"
python3 tools/generate-cask.py "$DENGZAI_VERSION" "$dmg_sha" "$cask_repo" "$stage/dengzai.rb"
rm -rf "$out"
mkdir -p "$out"
for asset in "${assets[@]}" SHA256SUMS.txt dengzai.rb; do mv "$stage/$asset" "$out/"; done
print -r -- "$out"
