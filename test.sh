#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build
swiftc -parse-as-library -module-cache-path .build/clang Sources/Core.swift Sources/Store.swift Sources/Theme.swift Sources/Editor.swift Sources/Texture.swift Tests/*.swift -o .build/tests
.build/tests
