---
name: ios-scroll-performance
description: Compare physical-device scroll smoothness of functionally verified iOS variants using native XCTest scroll/deceleration signposts and balanced repeated runs.
---

# Physical-device scroll performance

## Preconditions
- Require permission for using the target device and test apps. Use a connected unlocked physical iPhone, Developer Mode and ordinary authorized development signing. Do not bypass signing validation, provision new accounts or touch unrelated apps/data.
- Establish actual functional parity first. Use the same fixture, same visible start state, matched swipe speed and viewport, same Release optimization and same device/OS/power appearance settings. Record conditions and host load. Avoid competing builds, recording, or other activity.
- Use `XCTOSSignpostMetric.scrollingAndDecelerationMetric`, not elapsed wall time as FPS. For this protocol, perform an explicit warm-up outside measurement, validate actual displacement and reset to initial row y within tolerance. Record one fast up-swipe and then assert displacement/reset **outside** measured interval. The automatic XCTest warm-up is discarded by XCTest; do not discard an additional recorded sample.
- Repeat two separate five-sample sessions per implementation in ABBA order; if a run is incomplete, report actual order and retained samples. Use the same exact source revision and metrics in both.

## Evidence and analysis
- Export per-test metrics with `xcrun xcresulttool get test-results metrics --path <result.xcresult>` (check installed tool help for per-test selection), test summaries, and source hashes. Reject failed assertions, missing signposts and empty/non-positive animation intervals; missing samples are not zero hitches.
- Record hitch count, hitch duration (ms), hitch-time ratio (ms/s), system-reported FPS, animation duration (s), and available frame count; do not infer FPS from internal callbacks or missing counts. Compare individual samples/median/range. Note if signpost fields are suspect or measured intervals differ.
- Lower hitch-time ratio is better. FPS ranges that overlap are not proof of a meaningful difference; adaptive refresh rate isn't continuously 120 Hz. Avoid a general framework/performance claim from one screen/device.
- Sanitize raw per-test JSON before publishing: remove device IDs, personal device names, signing team IDs, credentials, private paths and unrelated logs. Keep clean CSV and result metadata. Record real demo separately, not during measurements.

Apple references: [native scrolling metric](https://developer.apple.com/documentation/xctest/xctossignpostmetric/scrollinganddecelerationmetric), [animation hitches with XCTest](https://developer.apple.com/videos/play/wwdc2020/10077/), [UI animation hitches](https://developer.apple.com/videos/play/tech-talks/10855/).
