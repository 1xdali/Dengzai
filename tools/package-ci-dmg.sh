#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
: "${DENGZAI_VERSION:?}" "${DENGZAI_BUILD_NUMBER:?}"
out="$PWD/.build/publish/v$DENGZAI_VERSION"
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/ci-dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
env -u DENGZAI_UPDATE_FEED_URL -u DENGZAI_UPDATE_PUBLIC_KEY zsh build.sh
app="$PWD/dist/灯仔.app"
codesign --verify --deep --strict "$app"
executable=$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")
[[ $(lipo -archs "$app/Contents/MacOS/$executable") == arm64 ]]
mkdir "$stage/image"
ditto "$app" "$stage/image/灯仔.app"
ln -s /Applications "$stage/image/Applications"
name="Dengzai-$DENGZAI_VERSION-arm64.dmg"
hdiutil create -srcfolder "$stage/image" -volname 灯仔 -format UDZO -imagekey zlib-level=9 "$stage/$name"
hdiutil verify "$stage/$name"
(cd "$stage" && shasum -a 256 "$name" > SHA256SUMS.txt)
dmg_sha=$(awk '{print $1}' "$stage/SHA256SUMS.txt")
cask_repo="${DENGZAI_UPDATE_REPOSITORY:-${GITHUB_REPOSITORY:-1xdali/Dengzai}}"
python3 tools/generate-cask.py "$DENGZAI_VERSION" "$dmg_sha" "$cask_repo" "$stage/dengzai.rb"
rm -rf "$out"
mkdir -p "$out"
mv "$stage/$name" "$stage/SHA256SUMS.txt" "$stage/dengzai.rb" "$out/"
