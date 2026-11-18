#!/bin/zsh
# Build the shareable DMG with every bundled feature plugin.
set -eu
DENGZAI_MAKE_DMG=1 exec zsh "${0:A:h:h}/build.sh" --with-plugins
