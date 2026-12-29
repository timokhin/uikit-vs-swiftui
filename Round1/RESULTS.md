# Experimental results — functional pilot

Date: 2026-12-28. Two independent implementers received the same specification and used the same model and reasoning effort, one sample per framework. Original approximate generation windows: SwiftUI 105 seconds; UIKit 126 seconds. Variant-only line counts: 392/540 (non-empty, non-// comment lines: 358/487). These are descriptive rather than time-to-verified or token/cost measurements.

## Conditions
- Xcode 27.2 (27B52); iOS 27.2 (24B8117); dedicated iPhone 18 Pro simulator; same arm64 Mac; Release optimization; sequential, shared fixture and UI suite.
- Fixture: 1,120 unique task IDs; 28 days; each 40 tasks, 14 completed. Month count 392/1120.
- Both passed static typechecking; UIKit issued a deprecation warning. The first attempted runtime run was interrupted before any test case executed because host load was extreme. It was not counted as either a framework pass or failure. Actual paired results below are from recovered runs.

| Stage | SwiftUI | UIKit | Notes |
|---|---:|---:|---|
| Initial raw | 4/7 | 7/7 | Two locale-format failures, one horizontal swipe failure for SwiftUI |
| Initial normalized | 6/7 | 7/7 | Same untouched implementations; both accept localized count grouping and check no unintended detail |
| First repair | 8/8 | 8/8 | SwiftUI horizontal gesture fixed, but no vertical displacement despite a green suite |
| Final (second SwiftUI repair) | 9/9 | 9/9 | Added precise shared displacement assertion; both passed |

Source hashes: exact initial SwiftUI SHA-256 `657446e6ce144d0639d8c5ac06f92f17b155fea30788501dab1a5c391a33985f`; UIKit initial and final `6385990d693aeeffe9175fabab75310cfb19331d033ae35e11340ddab4557c37`. First SwiftUI repair `eb3a838c8e8eb672f61f8ab935ac998de654a76ea5e7d56b1dd35319fb8af593`; final `5999a9d4e849d26b2febe42e97f5fbeb5c3efae8cc64275e12733c467fdd6586`. The initial variants and test source are preserved in Snapshots. First repair edit wall: approximately 35s; second edit wall: approximately 7s; excludes diagnostic and test time. Final SwiftUI variant 406 lines.

## Case-level results

| Check | SwiftUI normalized initial | UIKit initial | SwiftUI final | UIKit final |
|---|---|---|---|---|
| Initial counts and task UI | Pass | Pass | Pass | Pass |
| Filter persistence and independent toggle | Pass | Pass | Pass | Pass |
| Date and scale drilldown | Pass | Pass | Pass | Pass |
| Pinned date strip and restore row on Back | Pass | Pass | Pass | Pass |
| Actual horizontal swipe, no unintended detail | Fail | Pass | Pass | Pass |
| Sub-threshold pinch | Pass | Pass | Pass | Pass |
| Pinch commits both scale directions | Pass | Pass | Pass | Pass |
| Noninitial selected-day pinch roundtrip | Not in initial suite | Not in initial suite | Pass | Pass |
| Two vertical swipes move content; pinned strip | Not in initial suite | Not in initial suite | Pass | Pass |

A screenshot pair captured in the first SwiftUI repair showed Task 01.01 at the exact same position before and after two vertical swipes. Original SHA-256 for both files: `b4d7d652aad79123bf4f56e5011d2f6a1f40c3288ada5a51d8ee2dd9d9566b39`. The old test accepted a second visible row even with zero actual movement. The updated test09 requires loss of hittability/existence of the initial row or at least 40 points of upward motion; it verifies the pinned strip and count have not changed. After the second repair, the before and after screenshot files differed; after screenshot SHA-256 `3090e82e9def2fb1c8215d2ede0f10bc5c1316fd0fca226f55eea4bec88b9309`, task 01.21 was the first visible row. See screenshot manifest.

Compacted actual XCTest result summaries/test lists and selected logs are in Evidence. Device name and local path prefixes were normalized for privacy. Screenshot PNG metadata was removed; pixel content was not edited. Source snapshots retain exact hashes.

This experiment did not measure FPS, animation hitches, memory, or real-device performance. Functional gesture injection tests terminal outcomes, not visual feedback during a gesture or all cancellation/reversal cases. The final result is functional parity across these nine checks, not exhaustive parity or generalized superiority.
