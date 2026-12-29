#!/bin/bash
# Actual isolated simulator run. Invoke only after active product workers are idle.
# No use of existing devices; retain our dedicated device/results for inspection.
set -euo pipefail
cd "$(dirname "$0")"
H="$PWD"
runtime="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
devtype="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
device_name="SwiftUI UIKit Agent Benchmark (isolated)"
measure=0
smoke=0
anchor=0
scroll=0
gestures=0
order=(SwiftUI UIKit)
while [[ $# -gt 0 ]]; do
  case "$1" in
    --measure) measure=1 ;;
    --smoke) smoke=1 ;;
    --anchor) anchor=1 ;;
    --scroll) scroll=1 ;;
    --gestures) gestures=1 ;;
    --uikit-first) order=(UIKit SwiftUI) ;;
    --help) echo "Usage: $0 [--measure] [--uikit-first] [--smoke] [--anchor] [--scroll] [--gestures]"; exit 0 ;;
    *) echo "Unexpected option $1"; exit 2 ;;
  esac
  shift
done
mkdir -p Runs
run="$H/Runs/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir "$run"
exec > >(tee "$run/run.log") 2>&1
echo "Run dir: $run"
echo "Start UTC: $(date -u)"
xcodebuild -version | tee "$run/xcode-version.txt"
uname -m | tee "$run/host-arch.txt"
sysctl -n hw.model | tee "$run/host-model.txt"
# Verify runtime availability rather than silently switching simulator model or OS.
# Keep only the relevant model/runtime/dedicated device record, not user inventory.
xcrun simctl list -j | python3 -c '
import json,sys
d=json.load(sys.stdin); r,t,n=sys.argv[1:]
print(json.dumps(dict(runtimes=[x for x in d["runtimes"] if x["identifier"]==r],
devicetypes=[x for x in d["devicetypes"] if x["identifier"]==t],
devices={r:[x for x in d["devices"].get(r,[]) if x["name"]==n]}),indent=2))
' "$runtime" "$devtype" "$device_name" > "$run/simulators-before.json"
if ! python3 - "$run/simulators-before.json" "$runtime" "$devtype" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
assert any(x['identifier']==sys.argv[2] and x.get('isAvailable',False) and any(t['identifier']==sys.argv[3] for t in x.get('supportedDeviceTypes',[])) for x in d['runtimes']), 'Exact compatible runtime not available'
assert any(x['identifier']==sys.argv[3] for x in d['devicetypes']), 'Exact device type not available'
PY
then exit 2; fi
if [[ -f "$H/dedicated-device.txt" ]]; then
    udid="$(cat "$H/dedicated-device.txt")"
    python3 - "$run/simulators-before.json" "$runtime" "$udid" "$device_name" "$devtype" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
matching=[x for x in d['devices'].get(sys.argv[2],[]) if x['udid']==sys.argv[3] and x['name']==sys.argv[4] and x.get('deviceTypeIdentifier')==sys.argv[5] and x.get('isAvailable',False)]
assert len(matching)==1,'Previously created dedicated device missing/mismatched; stop, never substitute another device'
PY
else
    udid="$(xcrun simctl create "$device_name" "$devtype" "$runtime")"
    printf '%s\n' "$udid" > "$H/dedicated-device.txt"
fi
echo "Dedicated simulator UDID: $udid"
echo "$udid" > "$run/device.txt"
# Never shut down, erase, or launch any other simulator.
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl ui "$udid" appearance light
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 || true
./generate.py
shasum -a 256 ../SwiftUI/Variant.swift ../UIKit/Variant.swift Common/*.swift Tests/*.swift generate.py > "$run/source-sha256.txt"
printf 'variant\tphase\tstart_utc\tend_utc\tstatus\n' > "$run/status.tsv"
record() {
  local variant="$1" phase="$2" started="$3" rc="$4"
  printf '%s\t%s\t%s\t%s\t%s\n' "$variant" "$phase" "$started" "$(date -u +%FT%TZ)" "$rc" >> "$run/status.tsv"
}
export_result() {
  local p="$1"
  [[ -d "$p.xcresult" ]] || return 0
  xcrun xcresulttool get test-results summary --path "$p.xcresult" > "$p.summary.json" || true
  xcrun xcresulttool get test-results tests --path "$p.xcresult" > "$p.tests.json" || true
  xcrun xcresulttool get test-results metrics --path "$p.xcresult" > "$p.metrics.json" || true
  xcrun xcresulttool export attachments --path "$p.xcresult" --output-path "$p.attachments" || true
}
common=(-project "$H/Benchmark.xcodeproj" -configuration Release -destination "id=$udid" -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 CODE_SIGNING_ALLOWED=NO)
status=0
for variant in "${order[@]}"; do
  scheme="${variant}Benchmark"
  # Both variants are independently built once and installed by XCTest on the same simulator.
  started=$(date -u +%FT%TZ)
  rc=0
  xcodebuild "${common[@]}" -scheme "$scheme" -derivedDataPath "$run/Derived-$variant" build-for-testing 2>&1 | tee "$run/$variant.build.log" || rc=$?
  record "$variant" "build" "$started" "$rc"
  if [[ "$rc" -ne 0 ]]; then
    status=1
    continue
  fi
  touch "$run/$variant.built"
  started=$(date -u +%FT%TZ)
  rc=0
  p="$run/$variant.functional"
  testargs=()
  methods=(test01InitialState test02CompletedFilterAndIndependentToggle test03DateScaleAndGroupDrilldown test04DetailAndBackRestoresScroll test05HorizontalPaging test06PinchBelowThreshold test07PinchCommit)
  [[ "$smoke" -eq 0 ]] || methods=(test01InitialState)
  [[ "$anchor" -eq 0 ]] || methods+=(test08PinchPreservesSelectedDay)
  [[ "$scroll" -eq 0 ]] || methods+=(test09VerticalScrollActuallyMovesContent)
  [[ "$gestures" -eq 0 ]] || methods=(test05HorizontalPaging test09VerticalScrollActuallyMovesContent)
  for method in "${methods[@]}"; do
      testargs+=("-only-testing:$scheme"UITests"/BenchmarkUITests/$method")
  done
  xcodebuild "${common[@]}" -scheme "$scheme" -derivedDataPath "$run/Derived-$variant" -resultBundlePath "$p.xcresult" "${testargs[@]}" test-without-building 2>&1 | tee "$p.log" || rc=$?
  record "$variant" "functional" "$started" "$rc"
  [[ "$rc" -eq 0 ]] || status=1
  export_result "$p"
done
if [[ "$measure" -eq 1 ]]; then
  # Counterbalance performance runs: a second pass in reverse order. Five iterations
  # per XCTest metric per pass. Do not treat unavailable metric samples as zero.
  for variant in "${order[0]}" "${order[1]}" "${order[1]}" "${order[0]}"; do
    [[ -f "$run/$variant.built" ]] || continue
    counter="$run/$variant.measure.count"
    n=1
    [[ ! -f "$counter" ]] || n=$(( $(cat "$counter") + 1 ))
    echo "$n" > "$counter"
    scheme="${variant}Benchmark"
    for metric in test90ElapsedScrollFilterPaging test91NativeScrollingMetric; do
      p="$run/$variant.$metric.$n"
      rc=0
      started=$(date -u +%FT%TZ)
      xcodebuild "${common[@]}" -scheme "$scheme" -derivedDataPath "$run/Derived-$variant" -resultBundlePath "$p.xcresult" "-only-testing:$scheme"UITests"/BenchmarkUITests/$metric" test-without-building 2>&1 | tee "$p.log" || rc=$?
      record "$variant" "$metric.$n" "$started" "$rc"
      export_result "$p"
    done
  done
fi
echo "End UTC: $(date -u)"
echo "Results: $run"
echo "Dedicated device retained; no other devices altered."
exit "$status"
