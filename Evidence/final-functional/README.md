# Final functional verification

After the measured SwiftUI runtime repair, the SwiftUI Release build passed, the three targeted checks (02, 05, 09) passed, and the unchanged ten-check functional suite passed. UIKit was unchanged from its first runtime baseline, which passed all ten checks. See the source hashes and the actual targeted/full Xcode result summaries and test case lists. Simulator identifiers were removed; Xcode-reported results are otherwise preserved. This evidence is functional, not a physical FPS result.

The preserved pre-physical-geometry test source is byte-identical to the harness used for these functional runs. The later test92-only edit logs geometry outside the measured windows; the ten functional tests remain unchanged.

The public simulator runner no longer offers the obsolete prior-pilot reuse switch. Its exact measured runner revision is preserved in Git history; the implementation and test-source hashes reported in this evidence are unchanged.
