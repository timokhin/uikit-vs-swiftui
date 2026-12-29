# SwiftUI vs UIKit: an agentic UI benchmark

A small, reproducible pilot for **Engineering Notes #02** by Maxim Timokhin. Two independent coding agents implemented the same task-manager home screen using SwiftUI or UIKit, with a fully shared UI test harness. The fixture is synthetic; this project is not a production app.

## Functional results (December 28, 2026)

| | SwiftUI | UIKit |
|---|---:|---:|
| Initial variant source lines | 392 | 540 |
| Initial generation wall time (approximate, including orchestration) | 105 s | 126 s |
| Initial normalized functional checks | 6/7 | 7/7 |
| Implementation repairs | 2 | 0 |
| Final extended checks | 9/9 | 9/9 |

The original run showed 4/7 SwiftUI checks because two assertions mishandled locale-specific number grouping. After fixing the common harness for both variants (without modifying either implementation), 6/7 passed: a horizontal swipe opened task details. Its first repair produced a green 8/8 suite but broke vertical scrolling. A stronger, shared assertion detected the issue, and the second repair restored scrolling. Both variants ultimately passed all nine checks.

**A passing test suite is not sufficient evidence that a user interaction had the intended effect.** See [methodology and results](RESULTS.md), [the common specification](PROTOCOL.md), [original test outcomes](Evidence/), and [actual screenshots](Evidence/screenshots/).

### The regression in screenshots

| Before two swipes (repair 1) | After two swipes (repair 1) |
|---|---|
| ![Task 01.01 visible](Evidence/screenshots/repair1-before.png) | ![Still Task 01.01 visible](Evidence/screenshots/repair1-after.png) |

Original unmodified screenshots were byte-identical. Published versions have image metadata stripped; hashes are recorded in [the screenshot manifest](Evidence/screenshots/manifest.json).

| Final run: before | Final run: after |
|---|---|
| ![Task 01.01 first visible](Evidence/screenshots/final-before.png) | ![Task 01.21 first visible](Evidence/screenshots/final-after.png) |

## Physical-device scroll performance (December 29, 2026)

![Physical scroll performance chart: all five recorded samples per implementation](Evidence/physical/performance.png)

| Native scroll/deceleration metric | SwiftUI | UIKit |
|---|---:|---:|
| Measured swipes with a hitch | 3/5 | 0/5 |
| Median hitch time ratio (ms/s) | 6.647 | 0 |
| Hitch time ratio range (ms/s) | 0–6.738 | 0–0 |
| Median Xcode-reported FPS | 85.109 | 85.493 |
| FPS range | 84.076–86.326 | 85.307–85.959 |

Same iPhone 16 Pro, iOS 27.2.1, two final signed Release variants, same native XCTest scroll signpost, five recorded swipes each. SwiftUI recorded a ~16.67 ms hitch in three samples; UIKit recorded none. FPS ranges overlap. Xcode's frame-count export was zero for both despite positive duration and frame-rate readings; do not infer presented frame counts from it. This limited pilot suggests a hitch advantage for the UIKit implementation, not evidence of generally higher FPS. Runs were sequential in SwiftUI→UIKit order, and Mac host load was extremely high and falling. Layout geometry and exact visible rows traversed differ. These are important confounds, so the comparison is exploratory, not causal proof.

See [physical test setup](Performance/README.md), [raw sanitized evidence and limitations](Evidence/physical/README.md), and [sample CSV](Evidence/physical/samples.csv).

## Run it

Requires macOS, Xcode 27.2 (build 27B52 for the original experiment), Python 3, and the iOS 27.2 iPhone 18 Pro simulator runtime/device type. No third-party dependencies, signing for simulator, or network access required.

```bash
cd Harness
./run.sh --anchor --scroll --uikit-first   # all nine final functional checks, both variants
```

Open `Harness/Benchmark.xcodeproj` and select `SwiftUIBenchmark` or `UIKitBenchmark` to inspect/run the separate target in Xcode. The runner creates a new dedicated simulator and records its UUID locally (ignored by Git). Run sequentially, with other builds idle. It never uses, erases, or modifies unrelated devices; the dedicated simulator and run evidence remain available for inspection. Run output is under `Harness/Runs/`. It requires ordinary Xcode/CoreSimulator permissions. The same test cases and fixture apply to both variants.

For a faster smoke test run `./run.sh --smoke`. The two gesture cases alone: `./run.sh --gestures`.

### Repeat earlier stages without modifying the final sources

```bash
./reproduce-stage.sh initial-raw
./reproduce-stage.sh initial-normalized
./reproduce-stage.sh repair-1
```

Each command creates a separate scratch checkout of the two targets/harness for that stage, preserves the checked-in final state, and runs its original documented checks. An expected failure is still a nonzero test exit. The script prints the scratch path and retains its own dedicated simulator for inspection. Raw run metrics and exact wall time can vary with host load and automation; this is not a deterministic claim about timing.

## Repository layout

- `SwiftUI/Variant.swift`, `UIKit/Variant.swift`: exact final implementation sources.
- `Harness/Common/`: app launch shell and deterministic 1,120-task fixture.
- `Harness/Tests/BenchmarkUITests.swift`: shared nine functional tests plus exploratory performance tests.
- `Snapshots/`: original implementations and test harness versions including the first repair; enables historical reproduction.
- `Performance/`: separately reproducible physical-device test92 and runner.
- `Evidence/`: compact actual XCTest summaries, test lists and selected logs, plus screenshots with stripped metadata. Original device label and file path prefixes are normalized to prevent machine-specific disclosure.

## Scope and limits

One synthetic screen, one generation attempt per framework, same model and reasoning effort, simulator-only functional observations. Initial time includes orchestration and does not include subsequent build, diagnosis, repairs or testing. These are descriptive observations, not controlled token/cost measurements or a general verdict on either framework. The simulator functional results do not establish frame rate, memory use, animation hitches, accessibility completeness, or physical-device performance. The separate physical follow-up above reports exploratory scroll-specific data, not comprehensive performance. No personal data, private application code, or third-party packages are included.

The optional original `--measure` path uses exploratory XCTest metrics, including wall-clock automation time and a native scrolling signpost metric. These were **not run in the December 28 functional experiment**. Wall-clock test duration is not FPS. Missing metrics are not zero hitches. The December 29 physical follow-up uses the dedicated test92 and is reported separately with real samples and conditions.

## Citation

Use [CITATION.cff](CITATION.cff) for citation metadata. AI agents generated code and helped design and execute the harness; this repository documents the evidence, including failures.

## References for performance measurement

- [Apple: XCTOSSignpostMetric.scrollingAndDecelerationMetric](https://developer.apple.com/documentation/xctest/xctossignpostmetric/scrollinganddecelerationmetric)
- [Apple WWDC: Eliminate animation hitches with XCTest](https://developer.apple.com/videos/play/wwdc2020/10077/)
- [Apple Tech Talks: Explore UI animation hitches and the render loop](https://developer.apple.com/videos/play/tech-talks/10855/)

Prefer actual rendered-frame and hitch-time metrics from a physical device. Report hitch time ratio in milliseconds per second and active frame-rate observations with the measured conditions. A variable-refresh-rate display may not always target peak refresh rate, and an average FPS alone can obscure individual hitches.
