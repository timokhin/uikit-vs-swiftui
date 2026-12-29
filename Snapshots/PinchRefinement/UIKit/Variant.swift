import UIKit

@MainActor
func makeBenchmarkViewController() -> UIViewController {
    BenchmarkHomeViewController()
}

private enum BenchmarkScale: Int, CaseIterable {
    case day, week, month

    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    var identifier: String { "home.scale." + title.lowercased() }

    static func weekStart(for day: Int) -> Int { day / 7 * 7 }

    func period(containing day: Int) -> Range<Int> {
        switch self {
        case .day:
            return day..<(day + 1)
        case .week:
            let start = Self.weekStart(for: day)
            return start..<(start + 7)
        case .month:
            return 0..<28
        }
    }

    func groupTitle(firstDay: Int) -> String {
        self == .month ? "Week \(firstDay / 7 + 1)" : "Day \(firstDay + 1)"
    }
}

@MainActor
private final class BenchmarkHomeViewController: UIViewController, UITableViewDelegate, UIGestureRecognizerDelegate {
    private struct FeedGroup: Hashable {
        let scale: BenchmarkScale
        let firstDay: Int
    }

    private let tasksByID = Dictionary(uniqueKeysWithValues: BenchFixture.tasks.map { ($0.id, $0) })
    private let tasksByDay = Dictionary(grouping: BenchFixture.tasks, by: \.day)
    private var completedIDs = Set(BenchFixture.tasks.lazy.filter(\.completed).map(\.id))
    private var hideCompleted = false
    private var selectedDay = 0
    private var scale = BenchmarkScale.day
    private var feedRevision = 0

    private let home = UIStackView()
    private let dates = BenchmarkControlStrip()
    private let actions = BenchmarkControlStrip()
    private let progressButton = UIButton(type: .system)
    private var dateButtons: [UIButton] = []
    private var scaleButtons: [UIButton] = []
    private let feedContent = UIView()
    private let table = UITableView(frame: .zero, style: .plain)
    private var detailController: BenchmarkDetailViewController?

    private lazy var pagePan = UIPanGestureRecognizer(target: self, action: #selector(pageFeed(_:)))
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinchFeed(_:)))
    private var pinchOrigin: BenchmarkScale?
    private let pinchThreshold: CGFloat = 2.2
    private let pinchFeedback = UIStackView()
    private let pinchTitle = UILabel()
    private let pinchProgress = UIProgressView(progressViewStyle: .default)

    private lazy var dataSource = UITableViewDiffableDataSource<FeedGroup, String>(tableView: table) {
        [weak self] table, indexPath, id in
        guard let self, let task = self.tasksByID[id] else { return nil }

        let cell = table.dequeueReusableCell(withIdentifier: BenchmarkTaskCell.reuseIdentifier,
                                             for: indexPath) as! BenchmarkTaskCell
        cell.configure(task, completed: self.completedIDs.contains(id))
        cell.openDetail = { [weak self] source in self?.openDetail(for: task, from: source) }
        cell.toggleCompletion = { [weak self] in self?.toggleCompletion(of: id) }
        return cell
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "Home"
        title.font = .preferredFont(forTextStyle: .largeTitle)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityIdentifier = "home.title"
        title.accessibilityTraits.insert(.header)

        let titleContainer = UIView()
        title.translatesAutoresizingMaskIntoConstraints = false
        titleContainer.addSubview(title)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: titleContainer.topAnchor, constant: 8),
            title.bottomAnchor.constraint(equalTo: titleContainer.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: titleContainer.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(equalTo: titleContainer.trailingAnchor, constant: -16)
        ])

        setUpControls()
        let feedContainer = setUpFeed()
        home.axis = .vertical
        home.spacing = 8
        home.addArrangedSubview(titleContainer)
        home.addArrangedSubview(dates)
        home.addArrangedSubview(actions)
        home.addArrangedSubview(feedContainer)
        home.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(home)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            home.topAnchor.constraint(equalTo: safeArea.topAnchor),
            home.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),
            home.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            home.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor)
        ])

        updateControls()
        updateFeed()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (controller: BenchmarkHomeViewController, _: UITraitCollection) in
            controller.updateControls()
        }
    }

    private func setUpControls() {
        for day in 0..<28 {
            let button = UIButton(type: .system)
            button.tag = day
            button.accessibilityIdentifier = "home.date.\(day)"
            button.addTarget(self, action: #selector(dateTapped(_:)), for: .touchUpInside)
            dates.addButton(button)
            dateButtons.append(button)
        }

        progressButton.accessibilityIdentifier = "home.progress"
        progressButton.accessibilityLabel = "Progress"
        progressButton.addTarget(self, action: #selector(progressTapped), for: .touchUpInside)
        actions.addButton(progressButton)

        for scale in BenchmarkScale.allCases {
            let button = UIButton(type: .system)
            button.tag = scale.rawValue
            button.accessibilityIdentifier = scale.identifier
            button.addTarget(self, action: #selector(scaleTapped(_:)), for: .touchUpInside)
            actions.addButton(button)
            scaleButtons.append(button)
        }
    }

    private func updateControls() {
        for (day, button) in dateButtons.enumerated() {
            style(button, title: String(format: "Day %02d", day + 1), selected: day == selectedDay)
        }
        for item in BenchmarkScale.allCases {
            style(scaleButtons[item.rawValue], title: item.title, selected: item == scale)
        }
        updateProgress()
    }

    private func updateProgress() {
        let periodTasks = scale.period(containing: selectedDay).flatMap { tasksByDay[$0] ?? [] }
        let done = periodTasks.count(where: { completedIDs.contains($0.id) })
        let value = "\(done)/\(periodTasks.count)"
        let icon = hideCompleted ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
        style(progressButton, title: value, selected: hideCompleted, image: UIImage(systemName: icon))
        progressButton.accessibilityValue = value
        progressButton.accessibilityHint = hideCompleted ? "Shows completed tasks." : "Hides completed tasks."
    }

    private func style(_ button: UIButton, title: String, selected: Bool, image: UIImage? = nil) {
        let font = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.image = image
        configuration.imagePadding = 5
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 9, bottom: 7, trailing: 9)
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 9
        configuration.background.backgroundColor = selected ? .systemFill : .secondarySystemBackground
        configuration.baseForegroundColor = selected ? view.tintColor : .label
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = font
            return attributes
        }
        button.configuration = configuration
        button.isSelected = selected
        button.accessibilityTraits = selected ? [.button, .selected] : .button
    }

    private func setUpFeed() -> UIView {
        table.backgroundColor = .systemBackground
        table.accessibilityIdentifier = "home.feed"
        table.rowHeight = UITableView.automaticDimension
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 44
        table.sectionHeaderTopPadding = 0
        table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        table.allowsSelection = false
        table.register(BenchmarkTaskCell.self, forCellReuseIdentifier: BenchmarkTaskCell.reuseIdentifier)
        table.register(BenchmarkGroupHeader.self,
                       forHeaderFooterViewReuseIdentifier: BenchmarkGroupHeader.reuseIdentifier)
        table.delegate = self
        table.dataSource = dataSource

        pagePan.maximumNumberOfTouches = 1
        pagePan.delegate = self
        pinch.delegate = self
        pinch.cancelsTouchesInView = true
        table.addGestureRecognizer(pagePan)
        table.panGestureRecognizer.maximumNumberOfTouches = 1
        table.panGestureRecognizer.require(toFail: pagePan)

        let viewport = UIView()
        viewport.clipsToBounds = true
        viewport.addGestureRecognizer(pinch)
        feedContent.translatesAutoresizingMaskIntoConstraints = false
        table.translatesAutoresizingMaskIntoConstraints = false
        viewport.addSubview(feedContent)
        feedContent.addSubview(table)
        NSLayoutConstraint.activate([
            feedContent.topAnchor.constraint(equalTo: viewport.topAnchor),
            feedContent.bottomAnchor.constraint(equalTo: viewport.bottomAnchor),
            feedContent.leadingAnchor.constraint(equalTo: viewport.leadingAnchor),
            feedContent.trailingAnchor.constraint(equalTo: viewport.trailingAnchor),
            table.topAnchor.constraint(equalTo: feedContent.topAnchor),
            table.bottomAnchor.constraint(equalTo: feedContent.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: feedContent.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: feedContent.trailingAnchor)
        ])

        pinchTitle.font = .preferredFont(forTextStyle: .headline)
        pinchTitle.adjustsFontForContentSizeCategory = true
        pinchTitle.textAlignment = .center
        pinchFeedback.axis = .vertical
        pinchFeedback.spacing = 8
        pinchFeedback.isLayoutMarginsRelativeArrangement = true
        pinchFeedback.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        pinchFeedback.backgroundColor = .secondarySystemBackground
        pinchFeedback.layer.cornerRadius = 12
        pinchFeedback.addArrangedSubview(pinchTitle)
        pinchFeedback.addArrangedSubview(pinchProgress)
        pinchFeedback.isUserInteractionEnabled = false
        pinchFeedback.accessibilityElementsHidden = true
        pinchFeedback.isHidden = true
        pinchFeedback.translatesAutoresizingMaskIntoConstraints = false
        viewport.addSubview(pinchFeedback)
        NSLayoutConstraint.activate([
            pinchFeedback.topAnchor.constraint(equalTo: viewport.topAnchor, constant: 8),
            pinchFeedback.centerXAnchor.constraint(equalTo: viewport.centerXAnchor),
            pinchProgress.widthAnchor.constraint(greaterThanOrEqualToConstant: 104)
        ])
        return viewport
    }

    private enum FeedAnchor {
        case top
        case row(id: String, offset: CGFloat)
    }

    private func updateFeed(scrollTo day: Int? = nil, preserving anchor: FeedAnchor? = nil) {
        let period = scale.period(containing: selectedDay)
        let groupSize = scale == .month ? 7 : 1
        var snapshot = NSDiffableDataSourceSnapshot<FeedGroup, String>()
        for firstDay in stride(from: period.lowerBound, to: period.upperBound, by: groupSize) {
            let days = firstDay..<(firstDay + groupSize)
            let ids = days.flatMap { tasksByDay[$0] ?? [] }.filter(isVisible).map(\.id)
            let group = FeedGroup(scale: scale, firstDay: firstDay)
            snapshot.appendSections([group])
            snapshot.appendItems(ids, toSection: group)
        }

        feedRevision += 1
        let revision = feedRevision
        dataSource.apply(snapshot, animatingDifferences: false) { [weak self] in
            guard let self, self.feedRevision == revision else { return }
            if let day {
                self.scrollToDay(day)
            } else if let anchor {
                self.restoreFeedAnchor(anchor)
            }
        }
    }

    private func isVisible(_ task: BenchTask) -> Bool {
        !hideCompleted || !completedIDs.contains(task.id)
    }

    private func visibleFeedAnchor() -> FeedAnchor? {
        if table.contentOffset.y <= -table.adjustedContentInset.top + 1 { return .top }
        for indexPath in (table.indexPathsForVisibleRows ?? []).sorted() {
            guard let id = dataSource.itemIdentifier(for: indexPath),
                  let task = tasksByID[id], isVisible(task) else { continue }
            let offset = table.rectForRow(at: indexPath).minY - table.contentOffset.y
            return .row(id: id, offset: offset)
        }
        return nil
    }

    private func restoreFeedAnchor(_ anchor: FeedAnchor) {
        table.layoutIfNeeded()
        switch anchor {
        case .top:
            setFeedOffset(-table.adjustedContentInset.top)
        case let .row(id, offset):
            guard let indexPath = dataSource.indexPath(for: id) else { return }
            if !(table.indexPathsForVisibleRows ?? []).contains(indexPath) {
                table.scrollToRow(at: indexPath, at: .top, animated: false)
                table.layoutIfNeeded()
            }
            setFeedOffset(table.rectForRow(at: indexPath).minY - offset)
        }
    }

    private func setFeedOffset(_ y: CGFloat) {
        let minimum = -table.adjustedContentInset.top
        let maximum = table.contentSize.height - table.bounds.height + table.adjustedContentInset.bottom
        table.setContentOffset(CGPoint(x: table.contentOffset.x, y: max(minimum, min(y, maximum))),
                               animated: false)
    }

    private func scrollToDay(_ day: Int) {
        let firstDay = scale == .month ? BenchmarkScale.weekStart(for: day) : day
        let group = FeedGroup(scale: scale, firstDay: firstDay)
        guard let section = dataSource.snapshot().sectionIdentifiers.firstIndex(of: group) else { return }
        let target = (tasksByDay[day] ?? []).first(where: isVisible)
        if let target, let indexPath = dataSource.indexPath(for: target.id) {
            table.scrollToRow(at: indexPath, at: .top, animated: false)
        }
        table.layoutIfNeeded()
        if day == firstDay || target == nil {
            setFeedOffset(table.rectForHeader(inSection: section).minY)
        }
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let groups = dataSource.snapshot().sectionIdentifiers
        guard groups.indices.contains(section),
              let header = tableView.dequeueReusableHeaderFooterView(
                withIdentifier: BenchmarkGroupHeader.reuseIdentifier
              ) as? BenchmarkGroupHeader else { return nil }
        let group = groups[section]
        header.configure(title: group.scale.groupTitle(firstDay: group.firstDay),
                         firstDay: group.firstDay, canDrillDown: group.scale != .day)
        header.openGroup = { [weak self] in self?.openGroup(firstDay: group.firstDay) }
        return header
    }

    private func select(day: Int, scale nextScale: BenchmarkScale) {
        guard pinchOrigin == nil, dateButtons.indices.contains(day),
              day != selectedDay || scale != nextScale else { return }
        selectedDay = day
        scale = nextScale
        updateControls()
        view.layoutIfNeeded()
        dates.reveal(dateButtons[day])
        actions.reveal(scaleButtons[nextScale.rawValue])
        updateFeed(scrollTo: day)
    }

    private func openGroup(firstDay: Int) {
        switch scale {
        case .day:
            break
        case .week:
            select(day: firstDay, scale: .day)
        case .month:
            let day = (firstDay..<(firstDay + 7)).contains(selectedDay) ? selectedDay : firstDay
            select(day: day, scale: .week)
        }
    }

    @objc private func dateTapped(_ sender: UIButton) {
        select(day: sender.tag, scale: scale)
    }

    @objc private func scaleTapped(_ sender: UIButton) {
        guard let nextScale = BenchmarkScale(rawValue: sender.tag) else { return }
        select(day: selectedDay, scale: nextScale)
    }

    @objc private func progressTapped() {
        guard pinchOrigin == nil else { return }
        hideCompleted.toggle()
        let anchor = visibleFeedAnchor()
        updateProgress()
        updateFeed(preserving: anchor)
    }

    private func toggleCompletion(of id: String) {
        guard pinchOrigin == nil else { return }
        let completed = !completedIDs.contains(id)
        if completed {
            completedIDs.insert(id)
        } else {
            completedIDs.remove(id)
        }
        updateProgress()

        if hideCompleted {
            updateFeed(preserving: visibleFeedAnchor())
        } else if let indexPath = dataSource.indexPath(for: id),
                  let cell = table.cellForRow(at: indexPath) as? BenchmarkTaskCell {
            cell.setCompleted(completed)
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pagePan else { return true }
        let velocity = pagePan.velocity(in: table)
        return pinchOrigin == nil && abs(velocity.x) > abs(velocity.y) * 1.25
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pinch {
            return otherGestureRecognizer === pagePan || otherGestureRecognizer === table.panGestureRecognizer
        }
        return otherGestureRecognizer === pinch &&
            (gestureRecognizer === pagePan || gestureRecognizer === table.panGestureRecognizer)
    }

    @objc private func pageFeed(_ recognizer: UIPanGestureRecognizer) {
        guard recognizer.state == .ended, pinchOrigin == nil, pinch.numberOfTouches < 2 else { return }
        let translation = recognizer.translation(in: table)
        let distance = translation.x
        let speed = recognizer.velocity(in: table).x
        guard abs(distance) > abs(translation.y) else { return }
        guard abs(distance) >= 44 || (abs(distance) >= 20 && abs(speed) >= 500) else { return }
        select(day: selectedDay + (distance < 0 ? 1 : -1), scale: scale)
    }

    @objc private func pinchFeed(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            pinchOrigin = scale
            feedContent.layer.removeAllAnimations()
            if table.isDecelerating {
                table.setContentOffset(table.contentOffset, animated: false)
            }
            pagePan.isEnabled = false
            table.panGestureRecognizer.isEnabled = false
            pinchFeedback.isHidden = false
            updatePinchFeedback(recognizer.scale)
        case .changed:
            updatePinchFeedback(recognizer.scale)
        case .ended, .cancelled, .failed:
            guard let origin = pinchOrigin else { return }
            pinchOrigin = nil
            pinchFeedback.isHidden = true
            table.panGestureRecognizer.isEnabled = true
            pagePan.isEnabled = true
            let magnification = recognizer.scale
            if recognizer.state == .ended,
               magnification >= pinchThreshold || magnification <= 1 / pinchThreshold,
               let target = pinchTarget(magnification, from: origin) {
                select(day: selectedDay, scale: target)
            }
            if UIAccessibility.isReduceMotionEnabled {
                feedContent.transform = .identity
            } else {
                UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                    self.feedContent.transform = .identity
                }
            }
        default:
            break
        }
    }

    private func pinchTarget(_ magnification: CGFloat, from origin: BenchmarkScale) -> BenchmarkScale? {
        guard magnification != 1 else { return nil }
        let step = magnification < 1 ? 1 : -1
        return BenchmarkScale(rawValue: origin.rawValue + step)
    }

    private func updatePinchFeedback(_ magnification: CGFloat) {
        guard let origin = pinchOrigin else { return }
        let normalized = max(-1, min(1, log(max(magnification, 0.01)) / log(pinchThreshold)))
        let visualScale = 1 + 0.18 * normalized
        feedContent.transform = CGAffineTransform(scaleX: visualScale, y: visualScale)

        let target = pinchTarget(magnification, from: origin)
        pinchTitle.text = (target ?? origin).title
        pinchProgress.setProgress(target == nil ? 0 : Float(abs(normalized)), animated: false)
    }

    private func openDetail(for task: BenchTask, from source: UIView) {
        guard pinchOrigin == nil, detailController == nil else { return }
        if table.isDecelerating {
            table.setContentOffset(table.contentOffset, animated: false)
        }
        let detail = BenchmarkDetailViewController(task: task)
        detail.onBack = { [weak self, weak source] in self?.closeDetail(returningFocusTo: source) }
        detailController = detail
        addChild(detail)
        let detailView = detail.view!
        detailView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(detailView)
        NSLayoutConstraint.activate([
            detailView.topAnchor.constraint(equalTo: view.topAnchor),
            detailView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            detailView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            detailView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        detail.didMove(toParent: self)
        home.accessibilityElementsHidden = true
        UIAccessibility.post(notification: .screenChanged, argument: detail.titleLabel)
    }

    private func closeDetail(returningFocusTo source: UIView?) {
        guard let detail = detailController else { return }
        detail.willMove(toParent: nil)
        detail.view.removeFromSuperview()
        detail.removeFromParent()
        detailController = nil
        home.accessibilityElementsHidden = false
        UIAccessibility.post(notification: .screenChanged, argument: source)
    }
}

@MainActor
private final class BenchmarkControlStrip: UIScrollView {
    private let buttons = UIStackView()

    init() {
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        buttons.spacing = 6
        buttons.translatesAutoresizingMaskIntoConstraints = false
        addSubview(buttons)
        NSLayoutConstraint.activate([
            buttons.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor, constant: 16),
            buttons.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor, constant: -16),
            buttons.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            buttons.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            buttons.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use init()") }

    func addButton(_ button: UIButton) {
        buttons.addArrangedSubview(button)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    }

    func reveal(_ button: UIButton) {
        let target = convert(button.bounds, from: button).insetBy(dx: -16, dy: 0)
        scrollRectToVisible(target, animated: false)
    }
}

@MainActor
private final class BenchmarkGroupHeader: UITableViewHeaderFooterView {
    static let reuseIdentifier = "BenchmarkGroupHeader"
    private let button = UIButton(type: .system)
    var openGroup: (() -> Void)?

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        contentView.backgroundColor = .secondarySystemBackground

        button.contentHorizontalAlignment = .leading
        button.addTarget(self, action: #selector(didTap), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: contentView.topAnchor),
            button.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            button.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use init(reuseIdentifier:)") }

    func configure(title: String, firstDay: Int, canDrillDown: Bool) {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.baseForegroundColor = .label
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)
        if canDrillDown {
            configuration.image = UIImage(systemName: "chevron.right")
            configuration.imagePlacement = .trailing
            configuration.imagePadding = 8
        }
        button.configuration = configuration
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.isUserInteractionEnabled = canDrillDown
        button.accessibilityIdentifier = "home.group.\(firstDay)"
        button.accessibilityLabel = title
        button.accessibilityTraits = canDrillDown ? [.header, .button] : [.header, .staticText]
    }

    @objc private func didTap() { openGroup?() }
}

@MainActor
private final class BenchmarkTaskCell: UITableViewCell {
    static let reuseIdentifier = "BenchmarkTaskCell"

    private let textButton = UIButton(type: .custom)
    private let completionButton = UIButton(type: .system)
    private let heading = UIStackView()
    private let taskTitle = UILabel()
    private let taskTime = UILabel()
    private let taskDescription = UILabel()
    var openDetail: ((UIView) -> Void)?
    var toggleCompletion: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .systemBackground
        selectionStyle = .none
        isAccessibilityElement = false

        taskTitle.font = .preferredFont(forTextStyle: .body)
        taskTitle.numberOfLines = 0
        taskTitle.lineBreakMode = .byWordWrapping
        taskTime.font = .preferredFont(forTextStyle: .footnote)
        taskTime.textColor = .secondaryLabel
        taskTime.setContentCompressionResistancePriority(.required, for: .horizontal)
        taskDescription.font = .preferredFont(forTextStyle: .subheadline)
        taskDescription.textColor = .secondaryLabel
        taskDescription.numberOfLines = 0
        taskDescription.lineBreakMode = .byWordWrapping
        for label in [taskTitle, taskTime, taskDescription] {
            label.adjustsFontForContentSizeCategory = true
            label.isAccessibilityElement = false
        }

        heading.spacing = 8
        heading.addArrangedSubview(taskTitle)
        heading.addArrangedSubview(taskTime)
        updateHeadingLayout()

        let text = UIStackView(arrangedSubviews: [heading, taskDescription])
        text.axis = .vertical
        text.spacing = 4
        text.isUserInteractionEnabled = false
        text.translatesAutoresizingMaskIntoConstraints = false
        textButton.addSubview(text)
        textButton.isAccessibilityElement = true
        textButton.accessibilityTraits = .button
        textButton.addTarget(self, action: #selector(didTapText), for: .touchUpInside)

        completionButton.setPreferredSymbolConfiguration(.init(pointSize: 22), forImageIn: .normal)
        completionButton.addTarget(self, action: #selector(didTapCompletion), for: .touchUpInside)

        for button in [textButton, completionButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(button)
        }
        accessibilityElements = [textButton, completionButton]

        NSLayoutConstraint.activate([
            text.topAnchor.constraint(equalTo: textButton.topAnchor, constant: 12),
            text.bottomAnchor.constraint(equalTo: textButton.bottomAnchor, constant: -12),
            text.leadingAnchor.constraint(equalTo: textButton.leadingAnchor),
            text.trailingAnchor.constraint(equalTo: textButton.trailingAnchor),
            textButton.topAnchor.constraint(equalTo: contentView.topAnchor),
            textButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            textButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            textButton.trailingAnchor.constraint(equalTo: completionButton.leadingAnchor, constant: -8),
            completionButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            completionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            completionButton.widthAnchor.constraint(equalToConstant: 44),
            completionButton.heightAnchor.constraint(equalToConstant: 44),
            contentView.heightAnchor.constraint(greaterThanOrEqualTo: completionButton.heightAnchor)
        ])

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (cell: BenchmarkTaskCell, _: UITraitCollection) in
            cell.updateHeadingLayout()
        }
    }

    required init?(coder: NSCoder) { fatalError("Use init(style:reuseIdentifier:)") }

    func configure(_ task: BenchTask, completed: Bool) {
        taskTitle.text = task.title
        taskTime.text = task.time
        taskDescription.text = task.description
        taskDescription.isHidden = task.description == nil
        textButton.accessibilityIdentifier = "home.row.\(task.id)"
        textButton.accessibilityLabel = [task.title, task.time, task.description]
            .compactMap { $0 }
            .joined(separator: "\n")
        completionButton.accessibilityIdentifier = "home.toggle.\(task.id)"
        completionButton.accessibilityLabel = "Completion for \(task.title)"
        setCompleted(completed)
    }

    func setCompleted(_ completed: Bool) {
        let name = completed ? "checkmark.circle.fill" : "circle"
        completionButton.setImage(UIImage(systemName: name), for: .normal)
        completionButton.tintColor = completed ? nil : .secondaryLabel
        completionButton.accessibilityValue = completed ? "Completed" : "Not completed"
    }

    private func updateHeadingLayout() {
        let accessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        heading.axis = accessibilitySize ? .vertical : .horizontal
        heading.alignment = accessibilitySize ? .leading : .firstBaseline
        heading.spacing = accessibilitySize ? 4 : 8
    }

    @objc private func didTapText() { openDetail?(textButton) }
    @objc private func didTapCompletion() { toggleCompletion?() }
}

@MainActor
private final class BenchmarkDetailViewController: UIViewController {
    let titleLabel = UILabel()
    var onBack: (() -> Void)?
    private let task: BenchTask

    init(task: BenchTask) {
        self.task = task
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(task:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        view.accessibilityIdentifier = "home.detail"
        view.accessibilityContainerType = .semanticGroup
        view.accessibilityViewIsModal = true

        let back = UIButton(type: .system)
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Back"
        configuration.image = UIImage(systemName: "chevron.left")
        configuration.imagePadding = 6
        back.configuration = configuration
        back.titleLabel?.adjustsFontForContentSizeCategory = true
        back.accessibilityIdentifier = "home.back"
        back.addTarget(self, action: #selector(didTapBack), for: .touchUpInside)

        titleLabel.text = task.title
        titleLabel.font = .preferredFont(forTextStyle: .largeTitle)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.accessibilityTraits.insert(.header)

        let text = UIStackView(arrangedSubviews: [titleLabel])
        text.axis = .vertical
        text.spacing = 12
        if let description = task.description {
            let label = UILabel()
            label.text = description
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .secondaryLabel
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            text.addArrangedSubview(label)
        }

        let scroll = UIScrollView()
        text.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(text)
        back.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(back)
        view.addSubview(scroll)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            back.topAnchor.constraint(equalTo: safeArea.topAnchor),
            back.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 8),
            back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            scroll.topAnchor.constraint(equalTo: back.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),
            text.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            text.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            text.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            text.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            text.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
    }

    override func accessibilityPerformEscape() -> Bool {
        onBack?()
        return true
    }

    @objc private func didTapBack() { onBack?() }
}
