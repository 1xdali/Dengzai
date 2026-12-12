#!/bin/zsh
set -eu
cd "${0:A:h}"
zsh tools/check-architecture.sh
mkdir -p .build
python3 tools/incremental-swiftc.py .build/tests-inc .build/tests \
    -parse-as-library -D UNIT_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang \
    -- Sources/**/*.swift Tests/*.swift
.build/tests
