import Foundation
import SwiftUI
import UIKit

@MainActor
func makeBenchmarkViewController() -> UIViewController {
    UIHostingController(rootView: BenchmarkHome())
}

private enum BenchmarkScale: Int, CaseIterable, Hashable {
    case day, week, month

    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    var controlID: String { "home.scale.\(title.lowercased())" }

    var dayCount: Int {
        switch self {
        case .day: 1
        case .week: 7
        case .month: 28
        }
    }

    func adjacent(for magnification: CGFloat) -> Self? {
        if magnification == 1 { return nil }
        return Self(rawValue: rawValue + (magnification > 1 ? -1 : 1))
    }
}

private struct BenchmarkPeriod: Hashable {
    let scale: BenchmarkScale
    let firstDay: Int

    init(scale: BenchmarkScale, selectedDay: Int) {
        self.scale = scale
        firstDay = selectedDay / scale.dayCount * scale.dayCount
    }

    var days: Range<Int> { firstDay..<(firstDay + scale.dayCount) }
}

private enum BenchmarkFeedItem: Identifiable {
    enum ID: Hashable {
        case group(Int)
        case task(String)
    }

    case group(Int)
    case task(BenchTask)

    var id: ID {
        switch self {
        case .group(let day): .group(day)
        case .task(let task): .task(task.id)
        }
    }
}

private struct BenchmarkHome: View {
    private static let tasksByDay = Dictionary(grouping: BenchFixture.tasks, by: \.day)
    private static let dates = 0..<BenchmarkScale.month.dayCount

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedDay = 0
    @State private var scale = BenchmarkScale.day
    @State private var hideCompleted = false
    @State private var completedIDs = Set(BenchFixture.tasks.lazy.filter(\.completed).map(\.id))
    @State private var detailTask: BenchTask?
    @State private var feedPositions: [BenchmarkPeriod: BenchmarkFeedItem.ID] = [:]

    var body: some View {
        ZStack {
            home
                .accessibilityHidden(detailTask != nil)
                .allowsHitTesting(detailTask == nil)

            if let detailTask {
                BenchmarkDetail(task: detailTask) { self.detailTask = nil }
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private var home: some View {
        let period = BenchmarkPeriod(scale: scale, selectedDay: selectedDay)
        let tasks = period.days.flatMap { Self.tasksByDay[$0, default: []] }
        let done = tasks.lazy.filter { completedIDs.contains($0.id) }.count

        return VStack(alignment: .leading, spacing: 4) {
            Text("Home")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.title")
                .padding(.horizontal, 16)
                .padding(.top, 8)

            dateStrip
            progress(done: done, total: tasks.count)
            scaleControls
            Divider().accessibilityHidden(true)

            BenchmarkFeed(
                period: period,
                items: feedItems(for: period),
                completedIDs: completedIDs,
                position: Binding(
                    get: { feedPositions[period] },
                    set: { feedPositions[period] = $0 }
                ),
                openTask: { detailTask = $0 },
                toggleTask: toggleCompletion,
                openGroup: openGroup,
                changeScale: { scale = $0 },
                page: { selectDate(selectedDay + $0) }
            )
        }
    }

    private var dateStrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.dates, id: \.self) { day in
                        let label = String(format: "Day %02d", day + 1)
                        selectionButton(label, selected: selectedDay == day) { selectDate(day) }
                            .accessibilityIdentifier("home.date.\(day)")
                            .id(day)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selectedDay) { _, day in
                reader.scrollTo(day, anchor: .center)
            }
        }
    }

    private func progress(done: Int, total: Int) -> some View {
        let count = "\(done)/\(total)"

        return Button {
            // Update row positions and their accessibility hit targets together.
            hideCompleted.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: hideCompleted ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .accessibilityHidden(true)
                Text("Completed")
                Text(verbatim: count).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Completed tasks")
        .accessibilityValue(Text(verbatim: count))
        .accessibilityHint(hideCompleted ? Text("Shows completed tasks") : Text("Hides completed tasks"))
        .accessibilityAddTraits(hideCompleted ? .isSelected : [])
        .accessibilityIdentifier("home.progress")
        .padding(.horizontal, 16)
    }

    private var scaleControls: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BenchmarkScale.allCases, id: \.self) { option in
                    selectionButton(option.title, selected: scale == option) { scale = option }
                        .accessibilityIdentifier(option.controlID)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private func selectionButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: label)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(selected ? Color.primary : Color(uiColor: .secondarySystemBackground), in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func visibleTasks(on day: Int) -> [BenchTask] {
        let tasks = Self.tasksByDay[day, default: []]
        if hideCompleted { return tasks.filter { !completedIDs.contains($0.id) } }
        return tasks
    }

    private func feedItems(for period: BenchmarkPeriod) -> [BenchmarkFeedItem] {
        period.days.flatMap { day -> [BenchmarkFeedItem] in
            var items: [BenchmarkFeedItem] = []
            if period.scale != .month || day.isMultiple(of: BenchmarkScale.week.dayCount) {
                items.append(.group(day))
            }
            items.append(contentsOf: visibleTasks(on: day).map(BenchmarkFeedItem.task))
            return items
        }
    }

    private func selectDate(_ day: Int) {
        guard Self.dates.contains(day), day != selectedDay else { return }
        selectedDay = day

        let period = BenchmarkPeriod(scale: scale, selectedDay: day)
        switch scale {
        case .day:
            break
        case .week:
            feedPositions[period] = .group(day)
        case .month:
            if let task = visibleTasks(on: day).first {
                feedPositions[period] = .task(task.id)
            } else {
                let week = BenchmarkPeriod(scale: .week, selectedDay: day)
                feedPositions[period] = .group(week.firstDay)
            }
        }
    }

    private func openGroup(_ firstDay: Int) {
        switch scale {
        case .day:
            break
        case .week:
            selectedDay = firstDay
            scale = .day
        case .month:
            let week = BenchmarkPeriod(scale: .week, selectedDay: firstDay)
            if !week.days.contains(selectedDay) { selectedDay = firstDay }
            scale = .week
        }
    }

    private func toggleCompletion(_ task: BenchTask) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            if completedIDs.contains(task.id) {
                completedIDs.remove(task.id)
            } else {
                completedIDs.insert(task.id)
            }
        }
    }
}

private struct BenchmarkFeed: View {
    private enum GestureMode {
        case undecided, horizontal, vertical, pinch
    }

    private static let pinchThreshold: CGFloat = 2.2

    let period: BenchmarkPeriod
    let items: [BenchmarkFeedItem]
    let completedIDs: Set<String>
    @Binding var position: BenchmarkFeedItem.ID?
    let openTask: (BenchTask) -> Void
    let toggleTask: (BenchTask) -> Void
    let openGroup: (Int) -> Void
    let changeScale: (BenchmarkScale) -> Void
    let page: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var gestureActive = false
    @GestureState private var pinchMagnification: CGFloat?
    @State private var gestureMode = GestureMode.undecided

    private var scale: BenchmarkScale { period.scale }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        switch item {
                        case .group(let day):
                            groupHeader(day)
                        case .task(let task):
                            BenchmarkRow(task: task, completed: completedIDs.contains(task.id)) {
                                openTask(task)
                            } toggle: {
                                toggleTask(task)
                            }
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .buttonStyle(BenchmarkFeedButtonStyle(allowsActivation: gestureMode == .undecided))
                .disabled(isPinching)
            }
            .scrollPosition(id: $position, anchor: .top)
            .scrollDisabled(isPinching)
            .scrollClipDisabled()
            .accessibilityIdentifier("home.feed")
            // Replace the period's scroll view within the same animated viewport.
            .id(period)
            .animation(pinchMagnification == nil && !reduceMotion ? .easeOut(duration: 0.2) : nil) { feed in
                feed.scaleEffect(liveScale, anchor: .center)
            }

            if let magnification = pinchMagnification {
                pinchFeedback(magnification)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(feedGesture)
        .onChange(of: gestureActive) { _, active in
            if !active { gestureMode = .undecided }
        }
    }

    private var isPinching: Bool {
        if case .pinch = gestureMode { return true }
        return false
    }

    private var liveScale: CGFloat {
        let normalized = log(pinchMagnification ?? 1) / log(Self.pinchThreshold)
        return 1 + 0.18 * min(max(normalized, -1), 1)
    }

    private var pinchGesture: some Gesture<MagnifyGesture.Value> {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .updating($pinchMagnification) { value, magnification, _ in
                magnification = value.magnification
            }
            .onChanged { _ in gestureMode = .pinch }
            .onEnded { value in
                let magnification = value.magnification
                if magnification >= Self.pinchThreshold || magnification <= 1 / Self.pinchThreshold,
                   let target = scale.adjacent(for: magnification) {
                    changeScale(target)
                }
            }
    }

    private var feedGesture: some Gesture {
        pinchGesture
            .simultaneously(with: DragGesture(minimumDistance: 16))
            .updating($gestureActive) { _, active, _ in active = true }
            .onChanged { value in
                if case .undecided = gestureMode, let drag = value.second {
                    let movement = drag.translation
                    gestureMode = abs(movement.width) > abs(movement.height) * 1.35 ? .horizontal : .vertical
                }
            }
            .onEnded { value in
                guard value.first == nil, case .horizontal = gestureMode,
                      let movement = value.second?.translation,
                      abs(movement.width) >= 60,
                      abs(movement.width) > abs(movement.height) * 1.35 else { return }
                page(movement.width < 0 ? 1 : -1)
            }
    }

    private func pinchFeedback(_ magnification: CGFloat) -> some View {
        let target = scale.adjacent(for: magnification)
        let ratio = max(magnification, 1 / max(magnification, .leastNonzeroMagnitude))
        let progress = target == nil ? 0 : min(1, (ratio - 1) / (Self.pinchThreshold - 1))

        return VStack(spacing: 6) {
            Text(verbatim: (target ?? scale).title).font(.headline)
            ProgressView(value: Double(progress))
                .frame(width: 88)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func groupHeader(_ day: Int) -> some View {
        let label = scale == .month ? "Week \(day / BenchmarkScale.week.dayCount + 1)" : "Day \(day + 1)"

        if scale == .day {
            Text(verbatim: label)
                .font(.headline)
                .padding(.vertical, 10)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.group.\(day)")
        } else {
            Button {
                openGroup(day)
            } label: {
                HStack {
                    Text(verbatim: label)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.headline)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("home.group.\(day)")
        }
    }
}

private struct BenchmarkFeedButtonStyle: PrimitiveButtonStyle {
    let allowsActivation: Bool

    func makeBody(configuration: Configuration) -> some View {
        let activate = {
            if allowsActivation { configuration.trigger() }
        }

        return configuration.label
            .onTapGesture(perform: activate)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, activate)
    }
}

private struct BenchmarkRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let task: BenchTask
    let completed: Bool
    let open: () -> Void
    let toggle: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 4) {
                        if dynamicTypeSize.isAccessibilitySize {
                            title
                            time
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                title.frame(maxWidth: .infinity, alignment: .leading)
                                time.fixedSize(horizontal: true, vertical: false)
                            }
                        }

                        if let description = task.description {
                            Text(verbatim: description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: [task.title, task.description, task.time]
                    .compactMap { $0 }.joined(separator: "\n")))
                .accessibilityIdentifier("home.row.\(task.id)")

                Button(action: toggle) {
                    Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(completed ? Color.accentColor : Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(completed ? Text("Mark incomplete") : Text("Mark complete"))
                .accessibilityValue(completed ? Text("Completed") : Text("Incomplete"))
                .accessibilityIdentifier("home.toggle.\(task.id)")
            }

            Divider().accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(verbatim: task.title).font(.body)
    }

    private var time: some View {
        Text(verbatim: task.time)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
    }
}

private struct BenchmarkDetail: View {
    let task: BenchTask
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: back) {
                Label("Back", systemImage: "chevron.backward")
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("home.back")

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: task.title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)

                    if let description = task.description {
                        Text(verbatim: description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.detail")
            .accessibilityAction(.escape) { back() }
    }
}
