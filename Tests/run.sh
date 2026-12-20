#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
swiftc -module-cache-path "$TMPDIR/psstModules" App/Session/*.swift App/Model/Notice.swift App/Services/NoticeServices.swift Shared/Model/*.swift Tests/SessionChecks.swift -o "$build/checks"
"$build/checks"
