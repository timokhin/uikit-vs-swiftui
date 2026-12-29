import SwiftUI
import UIKit

@MainActor
func makeBenchmarkViewController() -> UIViewController {
    UIHostingController(rootView: BenchmarkHome())
}

private enum FeedScale: Int, CaseIterable {
    case day, week, month

    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    var identifier: String { "home.scale." + title.lowercased() }

    func range(containing day: Int) -> Range<Int> {
        switch self {
        case .day: day..<(day + 1)
        case .week: (day / 7 * 7)..<(day / 7 * 7 + 7)
        case .month: 0..<28
        }
    }

    var groupLength: Int { self == .month ? 7 : 1 }

    var moreDetail: Self { Self(rawValue: rawValue - 1) ?? self }
    var lessDetail: Self { Self(rawValue: rawValue + 1) ?? self }
}

// Only a recognized tap invokes the feed buttons. A horizontal drag moving
// across a wide row must never turn into a button activation on release.
private struct FeedTapButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onTapGesture {
                configuration.trigger()
            }
            .accessibilityAction {
                configuration.trigger()
            }
    }
}

@MainActor
private struct BenchmarkHome: View {
    private let tasksByDay: [Int: [BenchTask]]
    @State private var completed: Set<String>
    @State private var selectedDay = 0
    @State private var scale: FeedScale = .day
    @State private var hideCompleted = false
    @State private var detail: BenchTask?
    @GestureState private var magnification: CGFloat? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        let tasks = BenchFixture.tasks
        tasksByDay = Dictionary(grouping: tasks, by: \.day)
        _completed = State(initialValue: Set(tasks.filter(\.completed).map(\.id)))
    }

    private var period: Range<Int> { scale.range(containing: selectedDay) }
    private var groups: [Int] {
        Array(stride(from: period.lowerBound, to: period.upperBound, by: scale.groupLength))
    }

    private var progress: (done: Int, total: Int) {
        let tasks = period.flatMap { tasksByDay[$0] ?? [] }
        return (tasks.reduce(0) { count, task in
            count + (completed.contains(task.id) ? 1 : 0)
        }, tasks.count)
    }

    var body: some View {
        ZStack {
            home
                .opacity(detail == nil ? 1 : 0)
                .accessibilityHidden(detail != nil)
                .allowsHitTesting(detail == nil)

            if let detail {
                detailView(detail)
            }
        }
        .background(Color(uiColor: .systemBackground))
    }

    private var home: some View {
        VStack(spacing: 0) {
            header
            Divider()
            feed
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Home")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.title")
                .padding(.horizontal, 16)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    scaleControls
                    Spacer(minLength: 0)
                    progressButton
                }
                VStack(alignment: .leading, spacing: 4) {
                    scaleControls
                    progressButton
                }
            }
            .padding(.horizontal, 16)

            dateStrip
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var scaleControls: some View {
        HStack(spacing: 6) {
            ForEach(FeedScale.allCases, id: \.self) { option in
                Button {
                    setScale(option)
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .foregroundStyle(scale == option ? Color.white : Color.primary)
                        .background {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(scale == option ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(scale == option ? .isSelected : [])
                .accessibilityIdentifier(option.identifier)
            }
        }
    }

    private var progressButton: some View {
        let counts = progress
        return Button {
            changeList { hideCompleted.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: hideCompleted ? "eye.slash" : "checkmark.circle")
                    .accessibilityHidden(true)
                Text("\(counts.done)/\(counts.total)")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hideCompleted ? "Show completed tasks" : "Hide completed tasks")
        .accessibilityValue("\(counts.done)/\(counts.total)")
        .accessibilityIdentifier("home.progress")
    }

    private var dateStrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(0..<28) { day in
                        Button {
                            selectedDay = day
                        } label: {
                            Text(dayLabel(day))
                                .font(.subheadline.weight(.medium))
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .foregroundStyle(selectedDay == day ? Color.white : Color.primary)
                                .background {
                                    Capsule()
                                        .fill(selectedDay == day ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedDay == day ? .isSelected : [])
                        .accessibilityIdentifier("home.date.\(day)")
                        .id(day)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .onAppear { reader.scrollTo(selectedDay, anchor: .center) }
            .onChange(of: selectedDay) { _, day in
                reader.scrollTo(day, anchor: .center)
            }
        }
    }

    private var feed: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(groups, id: \.self) { firstDay in
                    Section {
                        ForEach(visibleTasks(in: firstDay)) { task in
                            taskRow(task)
                            Divider()
                        }
                    } header: {
                        groupHeader(firstDay)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
            .simultaneousGesture(feedGestures)
        }
        .accessibilityIdentifier("home.feed")
        .scrollDisabled(magnification != nil)
        .overlay(alignment: .top) {
            if let ratio = magnification {
                pinchIndicator(ratio)
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .id("\(scale.rawValue)-\(period.lowerBound)")
    }

    private func groupHeader(_ firstDay: Int) -> some View {
        let label = scale == .month ? "Week \(firstDay / 7 + 1)" : dayLabel(firstDay)
        return Button {
            switch scale {
            case .day: break
            case .week:
                selectedDay = firstDay
                setScale(.day)
            case .month:
                selectedDay = (firstDay..<(firstDay + 7)).contains(selectedDay) ? selectedDay : firstDay
                setScale(.week)
            }
        } label: {
            HStack {
                Text(label)
                    .font(.headline)
                Spacer()
                if scale != .day {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(FeedTapButtonStyle())
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel(label)
        .accessibilityIdentifier("home.group.\(firstDay)")
    }

    private func visibleTasks(in firstDay: Int) -> [BenchTask] {
        (firstDay..<(firstDay + scale.groupLength))
            .flatMap { tasksByDay[$0] ?? [] }
            .filter { !hideCompleted || !completed.contains($0.id) }
    }

    private func taskRow(_ task: BenchTask) -> some View {
        let done = completed.contains(task.id)
        return HStack(spacing: 10) {
            Button {
                changeList {
                    if done {
                        completed.remove(task.id)
                    } else {
                        completed.insert(task.id)
                    }
                }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(done ? Color.accentColor : Color.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(FeedTapButtonStyle())
            .accessibilityLabel("Completion for \(task.title)")
            .accessibilityValue(done ? "Completed" : "Not completed")
            .accessibilityIdentifier("home.toggle.\(task.id)")

            Button {
                detail = task
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.body)
                        .foregroundStyle(done ? Color.secondary : Color.primary)
                    if !task.time.isEmpty {
                        Text(task.time)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(FeedTapButtonStyle())
            .accessibilityLabel(task.title)
            .accessibilityValue(task.time)
            .accessibilityIdentifier("home.row.\(task.id)")
        }
    }

    private func detailView(_ task: BenchTask) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                detail = nil
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("home.back")

            Text(task.title)
                .font(.largeTitle.bold())
                .accessibilityIdentifier("home.detail")

            if !task.time.isEmpty {
                Text(task.time)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .systemBackground))
    }

    private var feedGestures: some Gesture {
        let pinch = MagnifyGesture(minimumScaleDelta: 0.01)
        let drag = DragGesture(minimumDistance: 12, coordinateSpace: .global)
        return pinch.simultaneously(with: drag)
            .updating($magnification) { value, state, _ in
                if let pinchValue = value.first {
                    state = pinchValue.magnification
                }
            }
            .onEnded { value in
                if let pinchValue = value.first {
                    let ratio = pinchValue.magnification
                    if ratio >= 2.2 {
                        setScale(scale.moreDetail)
                    } else if ratio <= 1 / 2.2 {
                        setScale(scale.lessDetail)
                    }
                    return
                }

                guard magnification == nil, let dragValue = value.second else { return }
                let x = dragValue.translation.width
                let y = dragValue.translation.height
                guard abs(x) > 60, abs(x) > abs(y) * 1.5 else { return }
                selectedDay = min(27, max(0, selectedDay + (x < 0 ? 1 : -1)))
            }
    }

    private func pinchIndicator(_ ratio: CGFloat) -> some View {
        let target = ratio >= 1 ? scale.moreDetail : scale.lessDetail
        let reached = ratio >= 2.2 || ratio <= 1 / 2.2
        let message = target == scale
            ? scale.title
            : reached ? "Release for \(target.title)" : "Pinch for \(target.title)"
        return Label(message, systemImage: reached ? "checkmark.circle.fill" : "arrow.up.left.and.arrow.down.right")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
    }

    private func setScale(_ value: FeedScale) {
        guard scale != value else { return }
        scale = value
    }

    private func changeList(_ update: () -> Void) {
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.15), update)
        }
    }

    private func dayLabel(_ day: Int) -> String {
        String(format: "Day %02d", day + 1)
    }
}
