#!/bin/zsh
set -eu
cd "${0:A:h}"
zsh tools/check-architecture.sh
mkdir -p .build
swiftc -parse-as-library -D UNIT_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/**/*.swift Tests/*.swift -o .build/tests
.build/tests
