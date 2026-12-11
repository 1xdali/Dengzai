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
name="Dengzai-$DENGZAI_VERSION-arm64.dmg"
DENGZAI_DMG_OUTPUT_DIR="$stage" \
DENGZAI_DMG_NAME="$name" \
DENGZAI_DMG_VOLNAME="灯仔" \
DENGZAI_DMG_SKIP_SHA256=1 \
  zsh tools/make-dmg.sh "$app"
(cd "$stage" && shasum -a 256 "$name" > SHA256SUMS.txt)
dmg_sha=$(awk '{print $1}' "$stage/SHA256SUMS.txt")
cask_repo="${DENGZAI_UPDATE_REPOSITORY:-${GITHUB_REPOSITORY:-1xdali/Dengzai}}"
python3 tools/generate-cask.py "$DENGZAI_VERSION" "$dmg_sha" "$cask_repo" "$stage/dengzai.rb"
rm -rf "$out"
mkdir -p "$out"
mv "$stage/$name" "$stage/SHA256SUMS.txt" "$stage/dengzai.rb" "$out/"
