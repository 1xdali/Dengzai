#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build
swiftc -parse-as-library -D WINDOW_TRANSITION_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/**/*.swift Tests/Windows/WindowTransitions.swift -o .build/window-transition-tests
.build/window-transition-tests "$@"
