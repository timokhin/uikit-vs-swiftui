import XCTest

final class BenchmarkUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(el("home.title").waitForExistence(timeout: 10))
    }

    override func tearDownWithError() throws {
        capture("End of " + name)
        app.terminate()
    }

    private func el(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func row(_ day: Int, _ index: Int) -> XCUIElement {
        el(String(format: "home.row.d%02d-t%02d", day, index))
    }

    private func toggle(_ day: Int, _ index: Int) -> XCUIElement {
        el(String(format: "home.toggle.d%02d-t%02d", day, index))
    }

    private func count(_ done: Int, _ total: Int, file: StaticString = #filePath, line: UInt = #line) {
        let progress = el("home.progress")
        // Accept locale digit grouping (e.g. 1 120 vs 1120), not different numeric values.
        let expected = "\(done)/\(total)"
        let predicate = NSPredicate { object, _ in
            guard let element = object as? XCUIElement,
                  let value = element.value as? String else { return false }
            return value.filter { !$0.isWhitespace && $0 != "," } == expected
        }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: progress)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed,
                       "expected \(done)/\(total), actual \(String(describing: progress.value))",
                       file: file, line: line)
    }

    private func capture(_ label: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = label
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = el(id)
        XCTAssertTrue(element.waitForExistence(timeout: 5), id, file: file, line: line)
        XCTAssertTrue(element.isHittable, id, file: file, line: line)
        element.tap()
    }

    func test01InitialState() {
        count(14, 40)
        XCTAssertTrue(el("home.date.0").isHittable)
        XCTAssertTrue(el("home.feed").exists)
        XCTAssertTrue(row(0, 0).isHittable)
        XCTAssertTrue(toggle(0, 0).isHittable)
        XCTAssertTrue(row(0, 1).isHittable)
        capture("Initial state")
    }

    func test02CompletedFilterAndIndependentToggle() {
        count(14, 40)
        press("home.progress")
        count(14, 40)
        XCTAssertFalse(row(0, 0).isHittable)
        XCTAssertTrue(row(0, 1).isHittable)
        capture("Hide completed")
        press("home.date.1")
        count(14, 40)
        XCTAssertFalse(row(1, 0).isHittable)
        XCTAssertTrue(row(1, 1).isHittable)
        press("home.scale.week")
        count(98, 280)
        XCTAssertFalse(row(0, 0).isHittable)
        press("home.scale.day")
        count(14, 40)
        XCTAssertTrue(row(1, 1).isHittable)
        XCTAssertFalse(row(1, 0).isHittable)
        press("home.progress")
        XCTAssertTrue(row(1, 0).isHittable)
        toggle(1, 1).tap()
        count(15, 40)
        XCTAssertTrue(row(1, 1).isHittable)
        XCTAssertFalse(el("home.detail").exists)
        toggle(1, 1).tap()
        count(14, 40)
        press("home.date.0")
        count(14, 40)
        capture("Filter restored and Day 01 unchanged")
    }

    func test03DateScaleAndGroupDrilldown() {
        press("home.date.1")
        count(14, 40)
        XCTAssertTrue(row(1, 0).isHittable)
        press("home.scale.week")
        count(98, 280)
        press("home.scale.day")
        count(14, 40)
        XCTAssertTrue(row(1, 0).isHittable, "Selected date survives scale changes")
        press("home.date.0")
        press("home.scale.week")
        count(98, 280)
        XCTAssertTrue(el("home.group.0").isHittable)
        capture("Week grouping")
        press("home.scale.month")
        count(392, 1120)
        XCTAssertTrue(el("home.group.0").isHittable)
        capture("Month grouping")
        press("home.group.0")
        count(98, 280)
        press("home.group.0")
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        capture("Drilldown Day 01")
    }

    func test04DetailAndBackRestoresScroll() {
        let feed = el("home.feed")
        XCTAssertTrue(feed.isHittable)
        let date = el("home.date.0")
        let before = date.frame
        feed.swipeUp()
        feed.swipeUp()
        XCTAssertTrue(date.isHittable)
        XCTAssertEqual(date.frame.minY, before.minY, accuracy: 3)
        let visible = (0..<40).filter { row(0, $0).isHittable && feed.frame.contains(row(0, $0).frame) }
        guard let index = visible.dropFirst().first ?? visible.first else {
            XCTFail("No fully visible task after scroll")
            return
        }
        XCTAssertGreaterThan(index, 0)
        let position = row(0, index).frame.minY
        capture("Pinned period after vertical scroll")
        row(0, index).tap()
        XCTAssertTrue(el("home.detail").waitForExistence(timeout: 5))
        let title = String(format: "Task %02d.%02d", 1, index + 1)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", title)).firstMatch.exists,
                      "Detail displays the selected task title")
        capture("Detail")
        press("home.back")
        count(14, 40)
        XCTAssertTrue(row(0, index).waitForExistence(timeout: 5))
        XCTAssertTrue(row(0, index).isHittable)
        XCTAssertEqual(row(0, index).frame.minY, position, accuracy: 10)
        capture("Back restores scroll")
    }

    func test05HorizontalPaging() {
        let feed = el("home.feed")
        feed.swipeLeft(velocity: .slow)
        XCTAssertFalse(el("home.detail").isHittable, "Horizontal swipe must not open detail")
        count(14, 40)
        XCTAssertTrue(row(1, 0).waitForExistence(timeout: 5))
        XCTAssertTrue(row(1, 0).isHittable)
        feed.swipeRight(velocity: .slow)
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        capture("Swipe back to Day 01")
    }

    func test06PinchBelowThreshold() {
        let feed = el("home.feed")
        feed.pinch(withScale: 1.3, velocity: 0.6)
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        capture("Subthreshold pinch remains Day")
    }

    func test07PinchCommit() {
        let feed = el("home.feed")
        feed.pinch(withScale: 0.35, velocity: -1)
        count(98, 280)
        capture("Pinch in to Week")
        feed.pinch(withScale: 0.35, velocity: -1)
        count(392, 1120)
        capture("Pinch in to Month")
        feed.pinch(withScale: 2.8, velocity: 1)
        count(98, 280)
        feed.pinch(withScale: 2.8, velocity: 1)
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        capture("Pinch out to Day")
    }

    // Supplementary noninitial-day anchor probe; separate from the baseline seven.
    func test08PinchPreservesSelectedDay() {
        press("home.date.1")
        count(14, 40)
        XCTAssertTrue(row(1, 0).isHittable)
        let feed = el("home.feed")
        feed.pinch(withScale: 0.35, velocity: -1)
        count(98, 280)
        feed.pinch(withScale: 0.35, velocity: -1)
        count(392, 1120)
        feed.pinch(withScale: 2.8, velocity: 1)
        count(98, 280)
        feed.pinch(withScale: 2.8, velocity: 1)
        count(14, 40)
        XCTAssertTrue(row(1, 0).isHittable, "Pinch round-trip retains noninitial Day 02")
        XCTAssertFalse(row(0, 0).isHittable, "Pinch does not reset to initial Day 01")
        capture("Pinch round trip retains Day 02")
    }

    // Supplementary scroll displacement probe. Pinned controls alone do not prove scroll.
    func test09VerticalScrollActuallyMovesContent() {
        let first = row(0, 0)
        let feed = el("home.feed")
        let date = el("home.date.0")
        XCTAssertTrue(first.isHittable)
        let firstY = first.frame.minY
        let dateY = date.frame.minY
        capture("Before vertical swipes")
        feed.swipeUp()
        feed.swipeUp()
        capture("After vertical swipes")
        XCTAssertTrue(feed.isHittable)
        XCTAssertFalse(el("home.detail").isHittable, "Vertical swipe must not open detail")
        XCTAssertTrue(date.isHittable)
        XCTAssertEqual(date.frame.minY, dateY, accuracy: 3)
        count(14, 40)
        let moved = !first.exists || !first.isHittable || first.frame.minY < firstY - 40
        XCTAssertTrue(moved, "Two vertical swipes must move first row offscreen or at least 40pt upward")
    }

    // V2 fixture has 0/1/2/3 explicit description lines. Verify actual accessible row
    // geometry and exact visible content contract, not model height or a test hook.
    func test10VariableRowHeightsAndDescriptions() {
        var heights: [CGFloat] = []
        for i in 0..<4 {
            let item = row(0, i)
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            XCTAssertTrue(item.isHittable, "Rows 0–3 should be accessible at default text size")
            let label = item.label
            let title = String(format: "Task 01.%02d", i + 1)
            XCTAssertTrue(label.contains(title), "Wrong title for row \(i): \(label)")
            for line in 1...3 {
                let note = String(format: "Note 01.%02d.%d", i + 1, line)
                XCTAssertEqual(label.contains(note), line <= i,
                               "Description content for row \(i), line \(line): \(label)")
            }
            let height = item.frame.height
            XCTAssertGreaterThan(height, 0)
            heights.append(height)
            print("V2 row \(i), expected description lines \(i), actual accessibility frame height \(height)pt")
        }
        for i in 1..<heights.count {
            XCTAssertGreaterThan(heights[i], heights[i - 1] + 5,
                                 "Natural row heights must increase as description lines are added: \(heights)")
        }
        capture("V2 actual 0-1-2-3 description rows")
    }

    // V2 addendum: unmeasured simulator demo with real, slow XCUI pinch gestures.
    // External screen recording provides intermediate-frame evidence. Assertions verify
    // terminal outcomes only; inspect the actual recording for continuous feed scaling.
    func test11DemoInteractivePinch() {
        let feed = el("home.feed")
        let first = row(0, 0)
        let strip = el("home.date.0")
        count(14, 40)
        XCTAssertTrue(first.isHittable)
        let initialY = first.frame.minY
        let dateY = strip.frame.minY
        capture("Demo initial variable-height rows")
        Thread.sleep(forTimeInterval: 1.0)

        // Ordinary scroll then return to top for each repeatable pinch.
        feed.swipeUp(velocity: .slow)
        XCTAssertTrue(!first.exists || !first.isHittable || first.frame.minY < initialY - 40)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        capture("Demo scrolled variable-height rows")
        Thread.sleep(forTimeInterval: 0.6)
        for _ in 0..<3 {
            if first.exists && first.isHittable && abs(first.frame.minY - initialY) <= 10 { break }
            feed.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.frame.minY, initialY, accuracy: 10)

        // Subthreshold gesture restores baseline. XCUI pinch cannot guarantee an in-gesture reversal.
        feed.pinch(withScale: 1.3, velocity: 0.22)
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        capture("Demo subthreshold pinch restored")
        Thread.sleep(forTimeInterval: 0.7)

        feed.pinch(withScale: 0.35, velocity: -0.30)
        count(98, 280)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        capture("Demo pinch committed Week")
        Thread.sleep(forTimeInterval: 0.7)
        feed.pinch(withScale: 0.35, velocity: -0.30)
        count(392, 1120)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        capture("Demo pinch committed Month")
        Thread.sleep(forTimeInterval: 0.7)
        feed.pinch(withScale: 2.8, velocity: 0.40)
        count(98, 280)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        Thread.sleep(forTimeInterval: 0.7)
        feed.pinch(withScale: 2.8, velocity: 0.40)
        count(14, 40)
        XCTAssertTrue(row(0, 0).isHittable)
        XCTAssertEqual(strip.frame.minY, dateY, accuracy: 3)
        capture("Demo pinch round trip Day")
        Thread.sleep(forTimeInterval: 1.0)
    }

    // Dedicated physical-device performance experiment. Apple system scroll/deceleration
    // signpost metric only. No UI automation wall time is interpreted as frame performance.
    func test92MatchedScrollSignpost() {
        let feed = el("home.feed")
        let first = row(0, 0)
        XCTAssertTrue(feed.isHittable)
        XCTAssertTrue(first.isHittable)
        let firstY = first.frame.minY
        let viewport = feed.frame
        print("V2PERF app frame pt=\(app.frame), feed viewport pt=\(viewport), first row Y pt=\(firstY)")
        for i in 0..<5 {
            let item = row(0, i)
            if item.exists { print("V2PERF initial row \(i) frame pt=\(item.frame)") }
        }
        // Snapshot-based observations outside measured window only. For lazy views the first
        // row may no longer exist; report exact visible anchor and displacement lower bound.
        func logVisible(_ stage: String) {
            let candidates = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "home.row.d00-"))
                .allElementsBoundByIndex
            let visible = candidates.map { ($0.identifier, $0.frame) }
                .filter { $0.1.intersects(viewport) && $0.1.height > 0 }
                .sorted { $0.1.minY < $1.1.minY }
            let top = visible.first.map { "\($0.0)@\($0.1.minY)" } ?? "unavailable"
            let bottom = visible.last.map { "\($0.0)@\($0.1.minY)" } ?? "unavailable"
            let delta = first.exists ? "first-row delta pt=\(firstY - first.frame.minY)" : "first row not in hierarchy (offscreen)"
            print("V2PERF \(stage): top=\(top), bottom=\(bottom), \(delta)")
        }

        func atStart() -> Bool {
            first.exists && first.isHittable && abs(first.frame.minY - firstY) <= 10
        }
        func resetToStart() {
            for _ in 0..<3 {
                if atStart() { break }
                feed.swipeDown(velocity: .fast)
            }
            XCTAssertTrue(atStart(), "Unable to reset to initial scroll position")
        }

        // Explicit warm-up: capture screenshots outside measurement and prove displacement.
        capture("Performance warm-up before swipe")
        logVisible("warmup start")
        feed.swipeUp(velocity: .fast)
        capture("Performance warm-up after swipe")
        logVisible("warmup end")
        XCTAssertTrue(!first.exists || !first.isHittable || first.frame.minY < firstY - 40,
                      "Warm-up must actually scroll content")
        resetToStart()

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        var invocation = 0
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            invocation += 1
            // Validate identical starting position outside measured window.
            XCTAssertTrue(atStart())
            logVisible("invocation \(invocation) start (first invocation discarded by XCTest)")
            startMeasuring()
            feed.swipeUp(velocity: .fast)
            stopMeasuring()
            logVisible("invocation \(invocation) end")
            // Verify displacement and reset outside measured window; no screenshots or
            // app-specific instrumentation during the measurement.
            XCTAssertTrue(!first.exists || !first.isHittable || first.frame.minY < firstY - 40,
                          "Measured upward swipe must move the content")
            resetToStart()
        }
    }

}
