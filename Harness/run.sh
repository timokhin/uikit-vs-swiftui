#!/bin/bash
# Actual isolated simulator run. Invoke only after active product workers are idle.
# No use of unrelated user devices; explicit option permits reusing only prior benchmark-owned v1 device.
set -euo pipefail
cd "$(dirname "$0")"
H="$PWD"
runtime="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
devtype="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
v2_name="SwiftUI UIKit Agent Benchmark v2 (isolated)"
v1_name="SwiftUI UIKit Agent Benchmark (isolated)"
v1_record="${BENCH_V1_RECORD:-}"
device_name="$v2_name"
reuse_v1=0
smoke=0
anchor=1
scroll=1
gestures=0
order=(SwiftUI UIKit)
while [[ $# -gt 0 ]]; do
  case "$1" in
    --smoke) smoke=1 ;;
    --reuse-v1-device) reuse_v1=1 ;;
    --anchor) anchor=1 ;;
    --scroll) scroll=1 ;;
    --gestures) gestures=1 ;;
    --uikit-first) order=(UIKit SwiftUI) ;;
    --help) echo "Usage: $0 [--uikit-first] [--smoke] [--anchor] [--scroll] [--gestures] [--reuse-v1-device]"; exit 0 ;;
    *) echo "Unexpected option $1"; exit 2 ;;
  esac
  shift
done
# Choose only an exact previously saved benchmark-owned device; never substitute.
reuse_udid=""
if [[ -f "$H/dedicated-device.txt" ]]; then
    [[ -s "$H/dedicated-device-name.txt" ]] || { echo "Missing dedicated name record"; exit 2; }
    device_name="$(cat "$H/dedicated-device-name.txt")"
    [[ "$device_name" == "$v2_name" || "$device_name" == "$v1_name" ]] || { echo "Unrecognized benchmark device"; exit 2; }
    if [[ "$reuse_v1" -eq 1 && "$device_name" != "$v1_name" ]]; then echo "V2 already has a different dedicated device; stop"; exit 2; fi
elif [[ "$reuse_v1" -eq 1 ]]; then
    [[ -n "$v1_record" && -s "$v1_record" ]] || { echo "Set BENCH_V1_RECORD to prior benchmark device record"; exit 2; }
    reuse_udid="$(cat "$v1_record")"
    device_name="$v1_name"
fi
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
if [[ -f "$H/dedicated-device.txt" || -n "$reuse_udid" ]]; then
    if [[ -n "$reuse_udid" ]]; then udid="$reuse_udid"; else udid="$(cat "$H/dedicated-device.txt")"; fi
    python3 - "$run/simulators-before.json" "$runtime" "$udid" "$device_name" "$devtype" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
matching=[x for x in d['devices'].get(sys.argv[2],[]) if x['udid']==sys.argv[3] and x['name']==sys.argv[4] and x.get('deviceTypeIdentifier')==sys.argv[5] and x.get('isAvailable',False)]
assert len(matching)==1,'Previously created dedicated device missing/mismatched; stop, never substitute another device'
PY
else
    udid="$(xcrun simctl create "$device_name" "$devtype" "$runtime")"
fi
printf '%s\n' "$udid" > "$H/dedicated-device.txt"
printf '%s\n' "$device_name" > "$H/dedicated-device-name.txt"
echo "Dedicated simulator UDID: $udid"
echo "$udid" > "$run/device.txt"
# Never shut down, erase, or launch any other simulator.
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl ui "$udid" appearance light
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 || true
./generate.py
shasum -a 256 ../SwiftUI/Variant.swift ../UIKit/Variant.swift Common/*.swift Tests/*.swift generate.py run.sh > "$run/source-sha256.txt"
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
  methods=(test01InitialState test02CompletedFilterAndIndependentToggle test03DateScaleAndGroupDrilldown test04DetailAndBackRestoresScroll test05HorizontalPaging test06PinchBelowThreshold test07PinchCommit test10VariableRowHeightsAndDescriptions)
  [[ "$smoke" -eq 0 ]] || methods=(test01InitialState)
  [[ "$smoke" -eq 1 ]] || methods+=(test08PinchPreservesSelectedDay test09VerticalScrollActuallyMovesContent)
  [[ "$gestures" -eq 0 ]] || methods=(test05HorizontalPaging test09VerticalScrollActuallyMovesContent)
  for method in "${methods[@]}"; do
      testargs+=("-only-testing:$scheme"UITests"/BenchmarkUITests/$method")
  done
  xcodebuild "${common[@]}" -scheme "$scheme" -derivedDataPath "$run/Derived-$variant" -resultBundlePath "$p.xcresult" "${testargs[@]}" test-without-building 2>&1 | tee "$p.log" || rc=$?
  record "$variant" "functional" "$started" "$rc"
  [[ "$rc" -eq 0 ]] || status=1
  export_result "$p"
done
echo "End UTC: $(date -u)"
echo "Results: $run"
echo "Dedicated device retained; no other devices altered."
exit "$status"
