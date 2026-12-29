# UIKit vs SwiftUI — an agentic UI benchmark

**Research by Maxim Timokhin · Engineering Notes #02**

A functional and physical-device UI experiment asking whether choosing a declarative or imperative framework changes the cost of obtaining **verified behavior** when coding agents implement the UI.

Two independent source implementations use the same deterministic synthetic task fixture, UI contracts, test harness and Release build conditions. No production application source code or user records are included. AI agents generated implementation code and assisted with harness design, measurements, and analysis.

![Actual SwiftUI and UIKit interactive pinch, side by side; separate simulator recordings, not synchronized timings](Media/pinch-demo.gif)

*Real simulator Day-to-Week pinch demonstration. Both feeds visibly scale during the gesture; pinned controls stay unscaled. Edited from separate recordings, not a performance comparison.*

## Repository layout

- `SwiftUI/` — Round 2 SwiftUI app implementation.
- `UIKit/` — Round 2 UIKit app implementation.
- `Harness/` — shared launch shell, fixture, deterministic Xcode project, UI tests, simulator runner, actual demo recording and physical signpost runner.
- `PROTOCOL.md` and `PINCH-ADDENDUM.md` — common specification and separately measured interactive pinch requirement.
- `Snapshots/`, `AgentUsage/`, `Evidence/` — source snapshots, measured CLI token counts, and sanitized real test/measurement evidence.
- `Round1/` — complete previous fixed-description pilot, separate runnable sources, tests, and physical-device measurements.
- `Prompts/` — task prompts for independent initial implementations, pinch scope change, and measured repairs with actual diagnostics.
- `Skills/` — public, reusable benchmarking workflows based on the applied method: token telemetry, actual UI behavior, and native scroll performance. They are repository-specific reproducibility skills rather than third-party or private agent instructions.
- `CITATION.cff`, `NOTICE`, `LICENSE`, `LICENSE-MATERIALS.md` — attribution, licensing, and citation.

## Run locally

Requires macOS, Xcode 27.2 (original build 27B52), Python 3, and iOS 27.2 with iPhone 18 Pro device type available in Simulator. FFmpeg/ffprobe are only needed for real demo video capture/frame extraction. No third-party app dependencies or network access required for the neutral simulator app.

```bash
git clone https://github.com/timokhin/uikit-vs-swiftui.git
cd uikit-vs-swiftui
open Harness/Benchmark.xcodeproj
```

Select `SwiftUIBenchmark` or `UIKitBenchmark` in Xcode and run its corresponding app on an authorized simulator. Use the same light appearance/settings for comparison.

### Common functional checks

```bash
cd Harness
./run.sh               # Build both Release targets and run all ten shared UI checks
./run.sh --smoke       # Fast initial-state check for both
./run.sh --gestures    # Horizontal paging and actual vertical movement
```

The runner creates a new dedicated benchmark simulator (or reuses the saved exact benchmark-owned device); it never selects or erases an unrelated simulator. Complete results are stored locally under `Harness/Runs/`. Do not run competing builds/test runners. Reproduce Round 1 separately via `cd Round1/Harness; ./run.sh --anchor --scroll --uikit-first`.

### Actual demo recording

After the functional runner has prepared its dedicated simulator:

```bash
cd Harness
./record-demo.sh
```

This separate unmeasured test captures real screen video and intermediate frames; use it to inspect actual live pinch scaling and scroll behavior. It never records during timing measurements. See `Harness/README.md` for one-variant and capture options.

### Physical-device performance (10 samples each)

Use an authorized connected and unlocked physical iPhone, Developer Mode, ordinary local Apple development signing, and appropriate development provisioning for the benchmark bundle IDs. The runner does not request automatic provisioning changes and must not be used on someone else's device. Do not run until both implementations meet the same shared functional contract.

```bash
cd Harness
BENCH_DEVICE='<your physical device ID>' BENCH_TEAM='<your authorized Apple development team ID>' ./measure.sh
```

Four sessions (SwiftUI, UIKit, UIKit, SwiftUI), five recorded swipes per session. Warm-up/reset/displacement checks occur outside measured windows. The scripts use Apple's native XCTest scroll/deceleration signpost metrics; report actual hitch count, hitch-time ratio, and instrument-reported frame rate with conditions and limitations. Missing data are not zero hitches. Never publish raw device identifiers or signing details.

## Round 1: fixed-description baseline

| Initial and final functional result | SwiftUI | UIKit |
|---|---:|---:|
| Initial source lines | 392 | 540 |
| Initial generation elapsed time (approx.) | 105 s | 126 s |
| Initial normalized checks | 6/7 | 7/7 |
| Implementation repairs | 2 | 0 |
| Final extended checks | 9/9 | 9/9 |

System signpost measurements on one physical iPhone 16 Pro (iOS 27.2.1, five swipes each, sequential SwiftUI then UIKit):

| Metric | SwiftUI | UIKit |
|---|---:|---:|
| Swipes with at least one hitch | 3/5 | 0/5 |
| Median hitch time ratio (ms/s) | 6.647 | 0.000 |
| Median Xcode-reported FPS | 85.109 | 85.493 |

These are exploratory observations, not causal proof. High and falling Mac load, single AB order and slightly different layout displacement limit interpretation; FPS ranges overlap. The frame count field was zero in both variants despite positive duration and frame rate: do not infer presented frame counts. See [Round 1 complete evidence](Round1/README.md).

## Round 2: variable-height tasks and continuous pinch gesture

Round 2 uses 1,120 synthetic tasks with exactly 280 each of zero, one, two and three explicit description lines. UI rows must grow naturally, preserving actual filtering, navigation and gesture contracts. The new pinch addendum requires live bounded feed scaling, stable pinned controls, threshold commit and restoration under the same interaction design.

Independent generation used Codex CLI (explicit same Sol/High settings), with actual usage objects from JSON telemetry; initial generation, new requirements and corrections are reported as separate phases. Cached tokens are a subset of input tokens and reasoning output is a subset of output.

### Generation and verified behavior

Codex CLI 0.169.0, model `gpt-6.2-sol`, high reasoning effort, independent tasks. Both initial variants compiled. The same later pinch amendment was a scope refinement, not a defect.

| Metric | SwiftUI | UIKit |
|---|---:|---:|
| Initial source lines | 510 | 787 |
| Initial agent wall time (s) | 266.268 | 487.722 |
| Initial input tokens | 172,601 | 397,357 |
| Initial input not recorded as cache read | 39,741 | 45,238 |
| Initial output tokens | 10,998 | 22,465 |
| Compile repairs after pinch amendment | 1 | 0 |
| First runtime baseline | 8/10 | 10/10 |
| Runtime repair turns | 1 | 0 |
| Final tests | 10/10 | 10/10 |
| Final source lines | 542 | 807 |

SwiftUI's pinch refinement initially failed type checking. After a compile repair, its first runtime suite exposed the wrong completion target after filtering/scale changes and an unintended task detail on horizontal swipe. One measured runtime repair addressed both. The targeted checks passed 3/3 and the unchanged functional suite passed 10/10; UIKit passed 10/10 without any repair after the common scope refinement.

| Cumulative agent effort through functional validation | SwiftUI | UIKit |
|---|---:|---:|
| Input tokens | 715,689 | 712,611 |
| Of which cache-read | 582,392 | 628,705 |
| Input not recorded as cache-read | 133,297 | 83,906 |
| Output tokens | 20,496 | 26,742 |
| Total input + output | 736,185 | 739,353 |
| Sum of agent turn wall times (s) | 517.541 | 622.467 |

The totals are nearly identical, with different cache/output composition. Cache-read and reasoning-output counts are subsets, not additive. These wall times exclude harness/test execution and operator time. See [per-phase usage](Evidence/agent-usage.csv), [baseline](Evidence/round2-baseline/) and [final functional evidence](Evidence/round2-final/).

### Physical-device performance and demo

Both separate demo checks passed 1/1. Actual intermediate video frames show feed scaling during the gesture, while pinned controls remain unscaled. Terminal pinch round-trip and subthreshold restoration passed. The UIKit Month progress count was partly clipped visually despite correct accessibility counts; no in-gesture reversal was verified. See [demo evidence](Evidence/round2-demo/).

The second physical batch completed on the same physical iPhone 16 Pro, iOS 27.2.1 (24B156), cable-connected, Release, four separate sessions in SwiftUI–UIKit–UIKit–SwiftUI order. Each session retained five native XCTest scrolling/deceleration signpost samples after a separate warm-up and XCTest's discarded first invocation.

| Physical-device metric | SwiftUI | UIKit |
|---|---:|---:|
| Swipes with at least one detected hitch | 6/10 | 0/10 |
| Total detected hitches | 7 | 0 |
| Median hitch time ratio (ms/s) | 3.324 | 0.000 |
| Hitch time ratio range (ms/s) | 0–9.974 | 0–0 |
| Median Xcode-reported FPS | 85.03 | 84.78 |
| Xcode-reported FPS range | 84.53–86.71 | 83.62–85.86 |
| Median scroll/deceleration interval (s) | 2.499 | 2.492 |

![All 20 native samples in ABBA order](Media/round2-scroll-performance.png)

UIKit registered fewer scroll hitches in both rounds. Its reported FPS was not higher in Round 2; ranges overlap. All twenty system frame-count values were zero despite positive durations and FPS. Do not derive actual presented frame counts from that field.

All retained samples passed matched start-position and actual displacement assertions. The as-built viewport measured 402×611 pt in SwiftUI vs 402×617.33 pt in UIKit; row heights were 40.33/62.33/82.33/102.33 pt vs 45.33/67.33/87.33/107.33 pt (0/1/2/3 description lines). The views can traverse different numbers of rows at equal travel. Host load (one-minute averages 22.10, 10.40, 7.35, 6.39) decreased; thermal state was not instrumented. ABBA reduces order effects without eliminating them. This is an implementation-specific workload comparison, not causal evidence for framework-wide superiority.

See [all raw sanitized measurements and geometry](Evidence/round2-physical/), [individual observations](Evidence/round2-physical/measurements.csv) and [summary statistics](Evidence/round2-physical/statistics.json).

### Reproduce agent-token measurement

Use an authorized Codex CLI installation. Each initial command creates a new scratch workspace, reads the common specification/fixture and measures a single implementation turn. It does not import the existing app sources or run Xcode.

```bash
python3 Tools/measure-agent.py SwiftUI --model gpt-6.2-sol --effort high
python3 Tools/measure-agent.py UIKit --model gpt-6.2-sol --effort high
# Use each command's printed scratch workspace for its own later refinement:
python3 Tools/measure-agent.py SwiftUI --phase pinch --workspace '<SwiftUI scratch>'
python3 Tools/measure-agent.py UIKit --phase pinch --workspace '<UIKit scratch>'
python3 Tools/summarize-usage.py AgentUsage
```

If the requested model is unavailable on your account, choose the same available model and reasoning effort for both and report that change; do not compare runs from different models as matched observations. The command consumes the account's normal model allowance. The public reproduction script uses the same CLI measurement method and neutral prompts, with project identifiers sanitized, and keeps private raw CLI stderr outside the repository. See [agent usage workflow](Skills/agent-token-measurement/SKILL.md) and [recorded token evidence](Evidence/agent-usage.csv).

## Attribution and citation

Code is licensed under Apache-2.0 ([LICENSE](LICENSE), [NOTICE](NOTICE)); research materials are CC BY 4.0 to the extent applicable ([LICENSE-MATERIALS.md](LICENSE-MATERIALS.md)). Please cite Maxim Timokhin and this repository when using the research. GitHub's “Cite this repository” action uses [CITATION.cff](CITATION.cff).

Apple references: [native scrolling metric](https://developer.apple.com/documentation/xctest/xctossignpostmetric/scrollinganddecelerationmetric), [animation hitches with XCTest](https://developer.apple.com/videos/play/wwdc2020/10077/), [UI animation hitches](https://developer.apple.com/videos/play/tech-talks/10855/). The system metrics are not a substitute for testing representative hardware or workloads.
