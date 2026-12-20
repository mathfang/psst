#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -D TESTING -module-cache-path "$PWD/build/modules" LocalProbe.swift LocalTests.swift -o build/tests
build/tests
swiftc -parse-as-library -typecheck -target arm64-apple-ios17.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -module-cache-path "$PWD/build/iosmodules" LocalProbe.swift
node --test Tests.mjs
