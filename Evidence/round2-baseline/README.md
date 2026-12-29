# Round 2 first runtime baseline

Both independent implementations had been refined to the same live-pinch addendum; SwiftUI also required one compile repair. On the same dedicated iPhone 18 Pro simulator, Release, Xcode 27.2: SwiftUI 8/10 (wrong completion target after filter/scale changes and unintended detail on horizontal swipe); UIKit 10/10. The shared variable-row test passed on both: independently observed accessibility frame heights SwiftUI 40.33/62.33/82.33/102.33 points and UIKit 45.33/67.33/87.33/107.33 points (0/1/2/3 description lines). Physical performance was not measured in this simulator run.

The two screenshots show actual baseline app content; the status bar and bottom home indicator are cropped for privacy and image metadata stripped. Visual differences are legitimate independent implementation differences, not pixel-identical workloads. Terminal pinch checks alone do not verify animation continuously.
