#!/bin/zsh
# Build the shareable DMG without any feature plugins.
set -eu
DENGZAI_MAKE_DMG=1 exec zsh "${0:A:h:h}/build.sh" --without-plugins
