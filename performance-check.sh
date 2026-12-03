#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build
swiftc -O -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/**/*.swift tools/probes/PerformanceProbe.swift -o .build/performance-probe
.build/performance-probe
