#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${BENCH_DEVICE:?Set your authorized physical device identifier locally}"
: "${BENCH_TEAM:?Set an authorized local Apple development team ID}"
out="$(mktemp -d "${TMPDIR:-/tmp}/agentic-ui-physical.XXXXXX")"
mkdir -p "$out/Harness" "$out/SwiftUI" "$out/UIKit"
cp -R Harness/Common Harness/Tests Harness/generate.py Harness/Benchmark.xcodeproj "$out/Harness/"
cp SwiftUI/Variant.swift "$out/SwiftUI/"
cp UIKit/Variant.swift "$out/UIKit/"
cp Performance/BenchmarkUITests.swift "$out/Harness/Tests/BenchmarkUITests.swift"
cp Performance/measure.sh "$out/Harness/measure.sh"
printf 'Isolated physical reproduction checkout: %s\n' "$out"
cd "$out/Harness"
./measure.sh
