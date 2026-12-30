#!/usr/bin/env bash
# Compiles the logic of WidgetCore and SharedStore on Linux and runs the chat
# tests. Files that need an Apple framework are left out. Needs Docker.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
for package in SharedStore WidgetCore; do
  mkdir -p "$work/$package/Sources/$package"
  cp "$root/Packages/$package/Package.swift" "$work/$package/"
  for file in "$root/Packages/$package/Sources/$package"/*.swift; do
    grep -qE '^import (SwiftUI|UIKit|CoreGraphics|ImageIO|AppIntents)' "$file" || cp "$file" "$work/$package/Sources/$package/"
  done
done
sed -i 's/^import Darwin$/import Glibc/' "$work"/SharedStore/Sources/SharedStore/*.swift
mkdir -p "$work/SharedStore/Tests/SharedStoreTests" "$work/WidgetCore/Tests/WidgetCoreTests"
echo 'import XCTest' > "$work/SharedStore/Tests/SharedStoreTests/Empty.swift"
tests="$root/Packages/WidgetCore/Tests/WidgetCoreTests"
cp -r "$tests/Fixtures" "$tests/ChatDraftTests.swift" "$tests/WidgetChatStateTests.swift" "$work/WidgetCore/Tests/WidgetCoreTests/"
docker run --rm -v "$work:/w" -w /w/WidgetCore swift:6.2-noble swift test 2>&1 | tee "$work/test.log"
# A run without tests also exits 0.
grep -q "ChatDraftTests' passed" "$work/test.log"
