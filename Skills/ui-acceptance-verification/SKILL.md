---
name: ui-acceptance-verification
description: Verify independent iOS UI implementations against the same behavioral contract, real gestures and variable-height row geometry, and capture reproducible demo evidence.
---

# UI acceptance verification

- Give both variants the same fixture, accessibility IDs, semantic user flows, Release configuration and simulator. Use only a newly created or explicitly identified benchmark-owned device; never erase or repurpose user devices.
- Verify initial visible counts, task identity, independent completion actions, filters, date paging, scale round trip, detail/Back and scroll preservation with the common XCTest suite.
- A swipe must actually move content: test the first visible row becoming non-hittable or changing y-position by a concrete amount, while pinned controls and progress remain unchanged. Check terminal behavior and absence of unintended navigation.
- For optional descriptions, verify 0, 1, 2 and 3 actual fixture lines, corresponding accessibility labels, and increasing natural-height row frames. Inspect real captured screenshots for clipping. No fixed row heights or test-only shortcuts.
- A pinch-to-scale contract must separately verify terminal scale/date and real continuous feed scaling during a live gesture. For real animation evidence, record a dedicated simulator demo using `simctl io recordVideo` and actual slow multitouch gestures. Inspect intermediate frames and stable pinned controls; terminal assertions do not verify animation. Do not claim unavailable gesture reversal or cancellation tests were observed.
- Preserve baseline source hashes and test artifacts. Distinguish shared harness error from variant defect. Apply equivalent harness changes to both; measure each implementation repair separately. A green build or an executed gesture is not evidence that the desired effect happened.
- Convert only actual demo frames to MP4/GIF, without synthesizing movement. Keep capture separate from timing/profiling.

Entry points: `Harness/run.sh` (functional) and `Harness/record-demo.sh` (unmeasured capture).
