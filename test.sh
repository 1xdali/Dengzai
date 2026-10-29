#!/bin/zsh
set -eu
cd "${0:A:h}"
swiftc -parse-as-library -module-cache-path /tmp/learning-notes-clang Sources/Core.swift Sources/Store.swift Tests/NoteTests.swift Tests/Runner.swift -o /tmp/learning-notes-tests
/tmp/learning-notes-tests
