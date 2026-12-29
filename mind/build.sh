#!/bin/sh
# mind/build.sh <out.dylib>: with Xcode's own SDK, because Theos has none with Foundation Models.
# iOS 27's has it for arm64e only; a phone that runs the other half goes without.
set -e
cd "$(dirname "$0")"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun swiftc -O -parse-as-library -module-name SovereignMind -target arm64e-apple-ios16.0 -sdk "$sdk" -emit-library \
  -Xlinker -weak_framework -Xlinker FoundationModels -Xlinker -weak_framework -Xlinker Translation -Xlinker -install_name -Xlinker @rpath/SovereignMind.dylib SovereignMind.swift -o "$1"
ldid -S "$1"
