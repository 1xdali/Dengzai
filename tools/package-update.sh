#!/bin/zsh
# Build both editions with signed updater ZIPs/appcasts and headless install DMGs.
set -euo pipefail
cd "${0:A:h:h}"
: "${DENGZAI_VERSION:?}" "${DENGZAI_BUILD_NUMBER:?}" "${DENGZAI_UPDATE_FEED_URL:?}" "${DENGZAI_UPDATE_PUBLIC_KEY:?}" "${DENGZAI_UPDATE_ASSET_BASE:?}" "${DENGZAI_SPARKLE_PRIVATE_KEY:?}"
actual_key=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | swift tools/update-public-key.swift)
[[ "$actual_key" == "$DENGZAI_UPDATE_PUBLIC_KEY" ]] || { echo 'The Sparkle signing key does not match the embedded public key' >&2; exit 1; }
sdk=$(zsh tools/fetch-sparkle.sh)
out="$PWD/dist/update/v$DENGZAI_VERSION"
mkdir -p .build "$out"
stage=$(mktemp -d "$PWD/.build/update-stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
assets=()
for edition in full lite; do
    if [[ "$edition" == full ]]; then
        mode=--with-plugins
        app="$PWD/dist/灯仔.app"
        volume='灯仔 全插件版'
        feed_name=appcast.xml
        feed_url=$DENGZAI_UPDATE_FEED_URL
    else
        mode=--without-plugins
        app="$PWD/dist/base/灯仔.app"
        volume='灯仔 轻量版'
        feed_name=appcast-lite.xml
        feed_url=${DENGZAI_UPDATE_FEED_URL%/*}/$feed_name
    fi
    env -u DENGZAI_SPARKLE_PRIVATE_KEY DENGZAI_UPDATE_FEED_URL="$feed_url" DENGZAI_MAKE_DMG=0 zsh build.sh "$mode"
    codesign --verify --deep --strict "$app"
    [[ $(lipo -archs "$app/Contents/MacOS/LearningNotes") == arm64 ]]
    [[ $(plutil -extract SUFeedURL raw "$app/Contents/Info.plist") == "$feed_url" ]]
    if [[ -n "${DENGZAI_PLUGIN_CATALOG_URL:-}" ]]; then
        [[ $(plutil -extract DengzaiPluginCatalogURL raw "$app/Contents/Info.plist") == "$DENGZAI_PLUGIN_CATALOG_URL" ]]
    fi
    if [[ "$edition" == full ]]; then
        [[ -s "$app/Contents/Resources/PluginCatalog.json" && -d "$app/Contents/Resources/Plugins" ]]
    else
        [[ ! -e "$app/Contents/Resources/PluginCatalog.json" && ! -e "$app/Contents/Resources/Plugins" ]]
    fi
    zip_name="Dengzai-$DENGZAI_VERSION-$edition-arm64.zip"
    dmg_name="Dengzai-$DENGZAI_VERSION-$edition-arm64.dmg"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/$zip_name"
    signature=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - -p "$stage/$zip_name")
    print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/$zip_name" "$signature"
python3 - "$stage/$zip_name" "$stage/$feed_name" "$signature" "$edition" <<'PY'
import base64, email.utils, os, sys, xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlsplit

archive, output = map(Path, sys.argv[1:3])
signature = sys.argv[3]
assert len(base64.b64decode(signature, validate=True)) == 64
base = os.environ['DENGZAI_UPDATE_ASSET_BASE'].rstrip('/')
url = urlsplit(base)
if not ((url.scheme == 'https' or (url.scheme == 'http' and url.hostname == '127.0.0.1'))
        and url.hostname and not url.username and not url.password and not url.query and not url.fragment):
    sys.exit('Invalid update archive base URL')
namespace = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
ET.register_namespace('sparkle', namespace)
def sparkle(name):
    return f'{{{namespace}}}{name}'

version = os.environ['DENGZAI_VERSION']
root = ET.Element('rss', version='2.0')
channel = ET.SubElement(root, 'channel')
ET.SubElement(channel, 'title').text = '灯仔全插件版' if sys.argv[4] == 'full' else '灯仔轻量版'
item = ET.SubElement(channel, 'item')
ET.SubElement(item, 'title').text = f'灯仔 {version}'
ET.SubElement(item, 'pubDate').text = email.utils.formatdate(usegmt=True)
ET.SubElement(item, sparkle('version')).text = os.environ['DENGZAI_BUILD_NUMBER']
ET.SubElement(item, sparkle('shortVersionString')).text = version
ET.SubElement(item, sparkle('minimumSystemVersion')).text = '13.0'
ET.SubElement(item, 'enclosure', {
    'url': f'{base}/{archive.name}', 'length': str(archive.stat().st_size),
    'type': 'application/octet-stream', sparkle('edSignature'): signature,
})
ET.ElementTree(root).write(output, encoding='utf-8', xml_declaration=True)
PY
    print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - "$stage/$feed_name"
    print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/$feed_name"
    mkdir "$stage/$edition"
    ditto "$app" "$stage/$edition/灯仔.app"
    ln -s /Applications "$stage/$edition/Applications"
    hdiutil create -srcfolder "$stage/$edition" -volname "$volume" -format UDZO "$stage/$dmg_name"
    hdiutil verify "$stage/$dmg_name"
    assets+=("$zip_name" "$dmg_name" "$feed_name")
done
(cd "$stage" && shasum -a 256 "${assets[@]}" > SHA256SUMS.txt)
for asset in "${assets[@]}" SHA256SUMS.txt; do mv "$stage/$asset" "$out/"; done
print -r -- "$out"
