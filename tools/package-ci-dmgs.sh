#!/bin/zsh
# Build both editions on a macOS runner without Finder or an online update source.
set -euo pipefail
cd "${0:A:h:h}"
: "${DENGZAI_VERSION:?}" "${DENGZAI_BUILD_NUMBER:?}"
out="$PWD/dist/ci/v$DENGZAI_VERSION"
mkdir -p .build "$out"
stage=$(mktemp -d "$PWD/.build/ci-dmgs.XXXXXX")
trap 'rm -rf "$stage"' EXIT
for edition in full lite; do
    if [[ "$edition" == full ]]; then
        mode=--with-plugins
        app="$PWD/dist/灯仔.app"
        volume='灯仔 全插件版'
    else
        mode=--without-plugins
        app="$PWD/dist/base/灯仔.app"
        volume='灯仔 轻量版'
    fi
    env -u DENGZAI_UPDATE_FEED_URL -u DENGZAI_UPDATE_PUBLIC_KEY -u DENGZAI_PLUGIN_CATALOG_URL \
        -u DENGZAI_PLUGIN_BASE_URL DENGZAI_MAKE_DMG=0 zsh build.sh "$mode"
    codesign --verify --deep --strict "$app"
    [[ $(lipo -archs "$app/Contents/MacOS/LearningNotes") == arm64 ]]
    resources="$app/Contents/Resources"
    if [[ "$edition" == full ]]; then
        python3 - "$resources" <<'PY'
import hashlib, json, sys
from pathlib import Path
root = Path(sys.argv[1])
catalog = json.loads((root / 'PluginCatalog.json').read_text())
assert catalog, 'Full edition must include plugins'
expected = {p.parent.name for p in Path('Plugins/Features').glob('*/plugin.json') if not p.parent.name.startswith(('.', '_'))}
assert {item['id'] for item in catalog} == expected
for item in catalog:
    package = root / 'Plugins' / f"{item['id']}-{item['version']}.dzplugin"
    assert hashlib.sha256(package.read_bytes()).hexdigest() == item['sha256']
PY
    else
        [[ ! -e "$resources/PluginCatalog.json" && ! -e "$resources/Plugins" ]]
    fi
    mkdir "$stage/$edition"
    ditto "$app" "$stage/$edition/灯仔.app"
    ln -s /Applications "$stage/$edition/Applications"
    name="Dengzai-$DENGZAI_VERSION-$edition-arm64.dmg"
    hdiutil create -srcfolder "$stage/$edition" -volname "$volume" -format UDZO "$stage/$name"
    hdiutil verify "$stage/$name"
done
(cd "$stage" && shasum -a 256 ./*.dmg > SHA256SUMS.txt)
mv "$stage"/*.dmg "$stage/SHA256SUMS.txt" "$out/"
