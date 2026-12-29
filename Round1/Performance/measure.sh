#!/bin/bash
# Physical-only signpost experiment, explicit device and existing team.
set -euo pipefail
cd "$(dirname "$0")"
: "${BENCH_DEVICE:?Set authorized physical destination identifier locally}"
: "${BENCH_TEAM:?Set authorized existing Apple development team ID locally}"
H="$PWD"
mkdir -p Runs
R="$H/Runs/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir "$R"
exec > >(tee "$R/console.log") 2>&1
echo "Run dir: $R"
D="${BENCH_REUSE_RUN:-$R}"
[[ "$D" == "$H"/Runs/* ]] || { echo "Invalid derived cache path"; exit 2; }
echo "Derived cache reused: $D"
date -u +%FT%TZ > "$R/start.txt"
xcodebuild -version > "$R/xcode-version.txt"
uname -m > "$R/host-arch.txt"
shasum -a 256 ../SwiftUI/Variant.swift ../UIKit/Variant.swift Common/*.swift Tests/*.swift generate.py > "$R/source-sha256.txt"
printf 'variant\tphase\tstart_utc\tend_utc\texit\n' > "$R/status.tsv"
record() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(date -u +%FT%TZ)" "$4" >> "$R/status.tsv"; }
# No -allowProvisioningUpdates/-allowProvisioningDeviceRegistration: use local existing signing.
common=(-project "$H/Benchmark.xcodeproj" -configuration Release -destination "id=$BENCH_DEVICE" -parallel-testing-enabled NO -maximum-concurrent-test-device-destinations 1 CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES "DEVELOPMENT_TEAM=$BENCH_TEAM" CODE_SIGN_STYLE=Automatic)
for v in SwiftUI UIKit; do
    t=$(date -u +%FT%TZ); rc=0
    uptime >> "$R/host-load.txt"
    xcodebuild "${common[@]}" -scheme "${v}Benchmark" -derivedDataPath "$D/Derived-$v" build-for-testing 2>&1 | tee "$R/$v.build.log" || rc=$?
    record "$v" build "$t" "$rc"
    [[ "$rc" -eq 0 ]] || { echo "Build/signing blocker; stop before tests."; exit "$rc"; }
done
# Separate ABBA sessions; each asks XCTest for 5 recorded iterations (+1 discarded automatically).
declare -a pass=(SwiftUI UIKit UIKit SwiftUI)
case "${BENCH_ORDER:-ABBA}" in
  AB) pass=(SwiftUI UIKit);;
  ABBA) pass=(SwiftUI UIKit UIKit SwiftUI);;
  *) echo "BENCH_ORDER must be AB or ABBA"; exit 2;;
esac
for i in "${!pass[@]}"; do
    v="${pass[$i]}"; t=$(date -u +%FT%TZ); rc=0
    n=$((i+1)); p="$R/$v.pass$n"
    uptime >> "$R/host-load.txt"
    xcodebuild "${common[@]}" -scheme "${v}Benchmark" -derivedDataPath "$D/Derived-$v" -resultBundlePath "$p.xcresult" "-only-testing:${v}BenchmarkUITests/BenchmarkUITests/test92MatchedScrollSignpost" test-without-building 2>&1 | tee "$p.log" || rc=$?
    record "$v" "signpost-pass$n" "$t" "$rc"
    if [[ -d "$p.xcresult" ]]; then
        xcrun xcresulttool get test-results summary --path "$p.xcresult" > "$p.summary.json" || true
        xcrun xcresulttool get test-results metrics --path "$p.xcresult" > "$p.metrics.json" || true
        xcrun xcresulttool get test-results tests --path "$p.xcresult" > "$p.tests.json" || true
    fi
    if [[ "$rc" -ne 0 ]]; then echo "Test failed; do not compare remaining results."; exit "$rc"; fi
    if [[ "$n" -eq 2 ]]; then
        python3 - "$R" <<'PY' || exit 3
import json,sys,pathlib
r=pathlib.Path(sys.argv[1])
for v,n in [('SwiftUI',1),('UIKit',2)]:
 p=r/f'{v}.pass{n}.metrics.json'
 try:d=json.loads(p.read_text())
 except Exception:raise SystemExit('Missing/unreadable metric data; stop, not zero')
 if not d:raise SystemExit('Empty metric data; stop, not zero')
PY
    fi
done
date -u +%FT%TZ > "$R/end.txt"
echo "Complete $R"
