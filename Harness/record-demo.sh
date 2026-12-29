#!/bin/bash
# Real simulator recording only; this script never runs performance metrics.
# Execute ONLY after parent confirms authorization, final variant source and idle host.
set -euo pipefail
cd "$(dirname "$0")"
H="$PWD"
[[ -s dedicated-device.txt ]] || { echo "Run the coordinated functional harness first to create its own dedicated simulator."; exit 2; }
udid="$(cat dedicated-device.txt)"
runtime="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
devtype="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
[[ -s dedicated-device-name.txt ]] || { echo "Missing dedicated benchmark name record"; exit 2; }
device_name="$(cat dedicated-device-name.txt)"
[[ "$device_name" == "SwiftUI UIKit Agent Benchmark v2 (isolated)" || "$device_name" == "SwiftUI UIKit Agent Benchmark (isolated)" ]] || { echo "Unrecognized benchmark device"; exit 2; }
xcrun simctl list -j | python3 -c '
import json,sys
d=json.load(sys.stdin); r,t,n,u=sys.argv[1:]
matching=[x for x in d["devices"].get(r,[]) if x.get("udid")==u and x.get("name")==n and x.get("deviceTypeIdentifier")==t and x.get("isAvailable",False)]
assert len(matching)==1,"Exact dedicated simulator not found; stop rather than select another"
' "$runtime" "$devtype" "$device_name" "$udid"
mkdir -p Demos
R="$H/Demos/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir "$R"
exec > >(tee "$R/console.log") 2>&1
echo "Demo outputs: $R"
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl ui "$udid" appearance light
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 || true
./generate.py
shasum -a 256 ../SwiftUI/Variant.swift ../UIKit/Variant.swift Common/*.swift Tests/*.swift generate.py ../PINCH-ADDENDUM.md > "$R/source-sha256.txt"
common=(-project "$H/Benchmark.xcodeproj" -configuration Release -destination "id=$udid" -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 CODE_SIGNING_ALLOWED=NO)
variants=(SwiftUI UIKit)
[[ "${1:-}" != "--uikit-first" ]] || variants=(UIKit SwiftUI)
[[ "${1:-}" != "--swiftui-only" ]] || variants=(SwiftUI)
[[ "${1:-}" != "--uikit-only" ]] || variants=(UIKit)
# Build both before recording, no video capture overhead during compilation.
for v in "${variants[@]}"; do
  xcodebuild "${common[@]}" -scheme "$v"Benchmark -derivedDataPath "$R/Derived-$v" build-for-testing 2>&1 | tee "$R/$v.build.log"
done
rec=""
cleanup() {
  if [[ -n "$rec" ]]; then
    kill -INT "$rec" 2>/dev/null || true
    wait "$rec" || true
    rec=""
  fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT TERM
printf 'variant\tvideo_start_utc\ttest_exit\tvideo_stop_utc\n' > "$R/status.tsv"
overall=0
for v in "${variants[@]}"; do
  video="$R/$v.real.mp4"
  started="$(date -u +%FT%TZ)"
  # Only this exact dedicated simulator is recorded. Never use 'booted'.
  xcrun simctl io "$udid" recordVideo --codec=h264 --force "$video" > "$R/$v.record.log" 2>&1 &
  rec=$!
  sleep 2
  kill -0 "$rec" 2>/dev/null || { echo "Screen recorder exited before test"; cleanup; exit 2; }
  rc=0
  xcodebuild "${common[@]}" -scheme "$v"Benchmark -derivedDataPath "$R/Derived-$v" -resultBundlePath "$R/$v.demo.xcresult" "-only-testing:$v"BenchmarkUITests/BenchmarkUITests/test11DemoInteractivePinch test-without-building 2>&1 | tee "$R/$v.demo.log" || rc=$?
  cleanup
  printf '%s\t%s\t%s\t%s\n' "$v" "$started" "$rc" "$(date -u +%FT%TZ)" >> "$R/status.tsv"
  if [[ -d "$R/$v.demo.xcresult" ]]; then
    xcrun xcresulttool get test-results summary --path "$R/$v.demo.xcresult" > "$R/$v.summary.json" || true
    xcrun xcresulttool get test-results tests --path "$R/$v.demo.xcresult" > "$R/$v.tests.json" || true
    xcrun xcresulttool export attachments --path "$R/$v.demo.xcresult" --filter '*.png' --output-path "$R/$v.screenshots" || true
  fi
  if [[ -s "$video" ]]; then
    ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate:format=duration -of json "$video" > "$R/$v.video-info.json"
    # Real unaltered frames at 4Hz, scaled for inspection; no generated visuals.
    mkdir "$R/$v.frames"
    ffmpeg -hide_banner -loglevel error -i "$video" -vf 'fps=4,scale=360:-2' "$R/$v.frames/frame-%05d.png"
  else
    echo "$v video missing"
    rc=2
  fi
  [[ "$rc" -eq 0 ]] || overall=1
done
echo "Review intermediate frames before selecting a short honest GIF clip. No performance metrics ran."
exit "$overall"
