#!/bin/zsh
# Exercise the real Sparkle driver in a disposable app, with no release credentials or DMG.
set -euo pipefail
cd "${0:A:h:h}"
sdk=$(zsh tools/fetch-sparkle.sh)
stage=$(mktemp -d "${TMPDIR:-/tmp}/dengzai-update-settings.XXXXXX")
server_pid=''
probe_pid=''
cleanup() {
    [[ -z "$probe_pid" ]] || kill "$probe_pid" 2>/dev/null || true
    [[ -z "$server_pid" ]] || kill "$server_pid" 2>/dev/null || true
    rm -rf "$stage"
}
trap cleanup EXIT
mkdir -p .build/clang "$stage/web" "$stage/next"
swiftc -parse-as-library -D WINDOW_TRANSITION_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang \
    -F "$sdk" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' \
    Sources/**/*.swift tools/probes/AppUpdateSettingsProbe.swift -o "$stage/Probe"
python3 - "$stage" <<'PY' &
import shutil, sys, time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
stage = Path(sys.argv[1])

class Handler(SimpleHTTPRequestHandler):
    def copyfile(self, source, output):
        if not self.path.endswith('.zip'):
            return shutil.copyfileobj(source, output)
        while chunk := source.read(32768):
            output.write(chunk)
            time.sleep(0.02)

server = ThreadingHTTPServer(('127.0.0.1', 0), partial(Handler, directory=stage / 'web'))
(stage / 'port').write_text(str(server.server_port))
server.serve_forever()
PY
server_pid=$!
for i in {1..100}; do [[ -s "$stage/port" ]] && break; sleep .05; done
base="http://127.0.0.1:$(cat "$stage/port")"
seed=$(openssl rand -base64 32)
key=$(print -r -- "$seed" | swift tools/update-public-key.swift)
app="$stage/InlineUpdateProbe.app"
contents="$app/Contents"
mkdir -p "$contents"/{MacOS,Frameworks}
cp "$stage/Probe" "$contents/MacOS/Probe"
ditto "$sdk/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
python3 - "$contents/Info.plist" "$base" "$key" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'wb') as output:
    plistlib.dump(dict(CFBundleExecutable='Probe', CFBundleName='InlineUpdateProbe',
        CFBundleIdentifier='local.dali.dengzai.inline-update-probe', CFBundlePackageType='APPL',
        CFBundleVersion='1', CFBundleShortVersionString='1.0.0', SUFeedURL=sys.argv[2]+'/appcast.xml',
        SUPublicEDKey=sys.argv[3], SUEnableAutomaticChecks=False, SUAllowsAutomaticUpdates=False,
        SUVerifyUpdateBeforeExtraction=True, SURequireSignedFeed=True), output)
PY
codesign --force --sign - "$app"
next="$stage/next/${app:t}"
ditto "$app" "$next"
plutil -replace CFBundleVersion -string 2 "$next/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string 1.0.1 "$next/Contents/Info.plist"
codesign --force --sign - "$next"
archive="$stage/web/update.zip"
ditto -c -k --sequesterRsrc --keepParent "$next" "$archive"
signature=$(print -r -- "$seed" | "$sdk/bin/sign_update" --ed-key-file - -p "$archive")
bytes=$(stat -f %z "$archive")
cat > "$stage/web/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><title>Inline update probe</title>
<item><title>1.0.1</title><sparkle:version>2</sparkle:version><sparkle:shortVersionString>1.0.1</sparkle:shortVersionString>
<enclosure url="$base/update.zip" length="$bytes" type="application/octet-stream" sparkle:edSignature="$signature"/></item>
</channel></rss>
XML
print -r -- "$seed" | "$sdk/bin/sign_update" --ed-key-file - "$stage/web/appcast.xml"
"$contents/MacOS/Probe" &
probe_pid=$!
wait "$probe_pid"
probe_pid=''
for i in {1..150}; do [[ -f "$stage/relaunched" ]] && break; sleep .1; done
[[ $(cat "$stage/relaunched") == 2 ]]
print 'PASS: Sparkle installed and relaunched the disposable app at build 2'
