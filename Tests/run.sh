#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
swiftc -module-cache-path "$TMPDIR/psstModules" VoiceLink/Peer.swift App/Session/*.swift App/Model/Notice.swift App/Services/NoticeServices.swift Shared/Model/*.swift Tests/SessionChecks.swift -o "$build/checks"
"$build/checks"
swiftc -module-cache-path "$TMPDIR/psstModules" VoiceLink/Peer.swift App/Session/*.swift App/Model/Notice.swift App/Services/NoticeServices.swift Shared/Model/*.swift Relay/LiveRelay.swift Tests/RelayChecks.swift -o "$build/relay-checks"
"$build/relay-checks"
swiftc -module-cache-path "$TMPDIR/psstModules" App/Voice/DuplexAudio.swift Tests/DuplexChecks.swift -o "$build/duplex-checks"
"$build/duplex-checks"
