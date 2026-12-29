#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage="${1:-}"
case "$stage" in
 initial-raw|initial-normalized|repair-1) ;;
 *) printf 'Usage: %s initial-raw|initial-normalized|repair-1\n' "$0" >&2; exit 2;;
esac
out="$(mktemp -d "${TMPDIR:-/tmp}/agentic-ui-stage.XXXXXX")"
mkdir -p "$out/Harness" "$out/SwiftUI" "$out/UIKit"
cp -R Harness/Common Harness/Tests Harness/generate.py Harness/run.sh "$out/Harness/"
cp Snapshots/Initial/SwiftUI/Variant.swift "$out/SwiftUI/"
cp Snapshots/Initial/UIKit/Variant.swift "$out/UIKit/"
case "$stage" in
 initial-raw) cp Snapshots/Initial/BenchmarkUITests.swift "$out/Harness/Tests/BenchmarkUITests.swift";;
 initial-normalized) cp Snapshots/Initial/BenchmarkUITests.normalized.swift "$out/Harness/Tests/BenchmarkUITests.swift";;
 repair-1) cp Snapshots/Repair1/SwiftUI.Variant.swift "$out/SwiftUI/Variant.swift"; cp Snapshots/Repair1/BenchmarkUITests.swift "$out/Harness/Tests/BenchmarkUITests.swift";;
esac
printf 'Isolated reproduction checkout: %s\n' "$out"
cd "$out/Harness"
case "$stage" in
 initial-raw) ./run.sh;;
 initial-normalized) ./run.sh --uikit-first;;
 repair-1) ./run.sh --anchor;;
esac
