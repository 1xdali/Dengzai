#!/bin/zsh
# Build the full-plugin app, signed updater ZIP/appcast and a headless install DMG.
set -euo pipefail
cd "${0:A:h:h}"
: "${DENGZAI_VERSION:?}" "${DENGZAI_BUILD_NUMBER:?}" "${DENGZAI_UPDATE_FEED_URL:?}" "${DENGZAI_UPDATE_PUBLIC_KEY:?}" "${DENGZAI_UPDATE_ASSET_BASE:?}" "${DENGZAI_SPARKLE_PRIVATE_KEY:?}"
actual_key=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | swift tools/update-public-key.swift)
[[ "$actual_key" == "$DENGZAI_UPDATE_PUBLIC_KEY" ]] || { echo 'The Sparkle signing key does not match the embedded public key' >&2; exit 1; }
sdk=$(zsh tools/fetch-sparkle.sh)
env -u DENGZAI_SPARKLE_PRIVATE_KEY DENGZAI_MAKE_DMG=0 zsh build.sh --with-plugins

app="$PWD/dist/灯仔.app"
codesign --verify --deep --strict "$app"
[[ $(lipo -archs "$app/Contents/MacOS/LearningNotes") == arm64 ]]
out="$PWD/dist/update/v$DENGZAI_VERSION"
mkdir -p "$out"
stage=$(mktemp -d "$PWD/.build/update-stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
zip_name="Dengzai-$DENGZAI_VERSION-full-arm64.zip"
dmg_name="Dengzai-$DENGZAI_VERSION-full-arm64.dmg"
ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/$zip_name"
signature=$(print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - -p "$stage/$zip_name")
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/$zip_name" "$signature"
python3 - "$stage/$zip_name" "$stage/appcast.xml" "$signature" <<'PY'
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
ET.SubElement(channel, 'title').text = '灯仔全插件版'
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
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - "$stage/appcast.xml"
print -r -- "$DENGZAI_SPARKLE_PRIVATE_KEY" | "$sdk/bin/sign_update" --ed-key-file - --verify "$stage/appcast.xml"

mkdir "$stage/image"
ditto "$app" "$stage/image/灯仔.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -srcfolder "$stage/image" -volname '灯仔 全插件版' -format UDZO -ov "$stage/$dmg_name"
hdiutil verify "$stage/$dmg_name"
mv "$stage/$zip_name" "$stage/$dmg_name" "$stage/appcast.xml" "$out/"
(cd "$out" && shasum -a 256 "$zip_name" "$dmg_name" appcast.xml > SHA256SUMS.txt)
print -r -- "$out"
