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
    # PenRunner owns the Apple-only PenEngine and PenScene.
    [[ ${file##*/} == PenRunner.swift ]] && continue
    grep -qE '^import (SwiftUI|UIKit|CoreGraphics|ImageIO|AppIntents|StoreKit|JavaScriptCore)' "$file" || cp "$file" "$work/$package/Sources/$package/"
  done
done
cp -r "$root/Packages/WidgetCore/Sources/WidgetCore/Resources" "$work/WidgetCore/Sources/WidgetCore/"
sed -i 's/^import Darwin$/import Glibc/' "$work"/SharedStore/Sources/SharedStore/*.swift
# Stand-ins for what those files and iOS provide. The chat tests use neither.
cat > "$work/SharedStore/Sources/SharedStore/Linux.swift" <<'SWIFT'
import Foundation
extension FileManager {
    func containerURL(forSecurityApplicationGroupIdentifier: String) -> URL? { nil }
}
public enum PhotoEncoding { public static let maxBytes = 2 * 1024 * 1024 }
SWIFT
cat > "$work/WidgetCore/Sources/WidgetCore/Linux.swift" <<'SWIFT'
@_exported import FoundationNetworking
import Foundation
enum PenReview {
    static func run(_ job: PenJob) async -> (report: PenReport, images: [RemoteRenderImage]) {
        fatalError("Pen rendering needs an Apple platform")
    }
}
enum ListFormatter {
    static func localizedString(byJoining items: [String]) -> String { items.joined(separator: ", ") }
}
extension URLSession {
    func bytes(for request: URLRequest) async throws -> (AsyncThrowingStream<UInt8, Error>, URLResponse) {
        throw URLError(.unsupportedURL)
    }
}
SWIFT
mkdir -p "$work/SharedStore/Tests/SharedStoreTests" "$work/WidgetCore/Tests/WidgetCoreTests"
echo 'import XCTest' > "$work/SharedStore/Tests/SharedStoreTests/Empty.swift"
tests="$root/Packages/WidgetCore/Tests/WidgetCoreTests"
cp -r "$tests/Fixtures" "$tests/ChatDraftTests.swift" "$tests/PhotoReplacementTests.swift" "$tests/WidgetChatStateTests.swift" "$work/WidgetCore/Tests/WidgetCoreTests/"
docker run --rm -v "$work:/w" -w /w/WidgetCore swift:6.2-noble swift test 2>&1 | tee "$work/test.log"
# A run without tests also exits 0.
grep -q "ChatDraftTests' passed" "$work/test.log"
grep -q "PhotoReplacementTests' passed" "$work/test.log"
