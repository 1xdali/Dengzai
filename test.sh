#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build
swiftc -parse-as-library -module-cache-path .build/clang Sources/Core.swift Sources/Store.swift Tests/NoteTests.swift Tests/Runner.swift -o .build/tests
.build/tests
