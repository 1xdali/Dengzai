#!/bin/zsh
# Build the shareable DMG with every bundled feature plugin.
set -eu
cd "${0:A:h:h}"
zsh build.sh
exec zsh tools/make-dmg.sh "$PWD/dist/灯仔.app"
