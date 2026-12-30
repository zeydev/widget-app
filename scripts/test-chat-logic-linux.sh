#!/usr/bin/env bash
# Compiles WidgetCore's logic on Linux and runs its chat tests. Only the views
# need Apple frameworks, so they are left out. Needs Docker.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
core="$work/WidgetCore"
mkdir -p "$core/Sources/WidgetCore" "$core/Tests/WidgetCoreTests"
cp -r "$root/Packages/SharedStore" "$work/"
cp "$root/Packages/WidgetCore/Package.swift" "$core/"
for file in "$root"/Packages/WidgetCore/Sources/WidgetCore/*.swift; do
  grep -qE '^import (SwiftUI|UIKit)' "$file" || cp "$file" "$core/Sources/WidgetCore/"
done
cp -r "$root/Packages/WidgetCore/Tests/WidgetCoreTests/Fixtures" "$core/Tests/WidgetCoreTests/"
for name in ChatDraftTests WidgetChatStateTests; do
  cp "$root/Packages/WidgetCore/Tests/WidgetCoreTests/$name.swift" "$core/Tests/WidgetCoreTests/"
done
docker run --rm -v "$work:/w" -w /w/WidgetCore swift:6.2-noble swift test 2>&1 | tee "$work/test.log"
# A run without tests also exits 0.
grep -q "ChatDraftTests' passed" "$work/test.log"
