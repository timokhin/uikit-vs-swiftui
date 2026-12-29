# Actual simulator demonstration, Round 2

Both unmeasured demo tests passed 1/1 on the dedicated iPhone 18 Pro simulator (iOS 27.2). Both independently captured native simulator videos show intermediate feed scale variation during a slow pinch, pinned controls remaining unscaled, and Day–Week–Month–Week–Day terminal states. A subthreshold gesture restores the original scale. Within-one-gesture reversal was not verified.

The [actual GIF](../../Media/pinch-demo.gif) uses SwiftUI video 62–66.5 s (last real frame held for 2 s for presentation) and UIKit video 41–47.5 s. The source recordings are separate, not synchronized; crop removes top status bar, with static framework labels added. This is illustrative screen recording, not a performance measurement. No generated UI frames. The simulator video stream frame-rate metadata is not display FPS.

Visual caveat: UIKit's Month progress count was partly clipped at its left edge; the accessible progress count was correct. No clipping was observed in ordinary Day/Week progress. No new implementation repairs were made solely for this observation. Physical scroll measures do not include recording overhead.
