#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
version=2.10.1
digest=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
cache="$PWD/.build/sparkle"
sdk="$cache/$version"
archive="$cache/Sparkle-$version.tar.xz"
if [[ ! -f "$sdk/.verified" ]]; then
    mkdir -p "$cache"
    tmp=$(mktemp -d "$cache/download.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    if [[ ! -f "$archive" || $(shasum -a 256 "$archive" | cut -d ' ' -f 1) != "$digest" ]]; then
        curl --fail --location --silent --show-error --retry 3 --connect-timeout 15 --max-time 600 \
            "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$tmp/archive"
        [[ $(shasum -a 256 "$tmp/archive" | cut -d ' ' -f 1) == "$digest" ]] || { echo 'Sparkle SDK checksum mismatch' >&2; exit 1; }
        mv "$tmp/archive" "$archive"
    fi
    mkdir "$tmp/sdk"
    tar -xf "$archive" -C "$tmp/sdk"
    [[ -d "$tmp/sdk/Sparkle.framework" && -x "$tmp/sdk/bin/sign_update" ]]
    touch "$tmp/sdk/.verified"
    rm -rf "$sdk"
    mv "$tmp/sdk" "$sdk"
fi
print -r -- "$sdk"
