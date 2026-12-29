import UIKit

@MainActor
func makeBenchmarkViewController() -> UIViewController {
    HomeViewController()
}

private enum FeedScale: Int, CaseIterable {
    case day, week, month

    var label: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }
}

private struct FeedGroup {
    let firstDay: Int
    let label: String
    let tasks: [BenchTask]
}

private func dayLabel(_ day: Int) -> String {
    String(format: "Day %02d", day + 1)
}

@MainActor
private final class HomeViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate {
    private let tasks = BenchFixture.tasks
    private var completion = Set(BenchFixture.tasks.filter(\.completed).map(\.id))
    private var selectedDay = 0
    private var scale: FeedScale = .day
    private var hideCompleted = false
    private var groups: [FeedGroup] = []

    private let progress = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private let datesScroll = UIScrollView()
    private let datesStack = UIStackView()
    private var dates: [UIButton] = []
    private var scaleButtons: [UIButton] = []
    private let scaleFeedback = UILabel()
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    private lazy var pagingPan = UIPanGestureRecognizer(target: self, action: #selector(handlePaging(_:)))
    private var isPinching = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        configureLayout()
        configureGestures()
        refresh(resetScroll: true)
    }

    private func configureLayout() {
        let title = UILabel()
        title.text = "Home"
        title.font = .preferredFont(forTextStyle: .largeTitle)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityTraits.insert(.header)
        title.accessibilityIdentifier = "home.title"

        let scales = UIStackView()
        scales.axis = .horizontal
        scales.distribution = .fillEqually
        scales.spacing = 8
        for item in FeedScale.allCases {
            let button = UIButton(type: .system)
            button.tag = item.rawValue
            button.accessibilityIdentifier = "home.scale.\(item.label.lowercased())"
            button.accessibilityLabel = item.label
            button.addTarget(self, action: #selector(selectScale(_:)), for: .touchUpInside)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            scaleButtons.append(button)
            scales.addArrangedSubview(button)
        }

        datesScroll.showsHorizontalScrollIndicator = false
        datesScroll.alwaysBounceHorizontal = true
        datesStack.axis = .horizontal
        datesStack.spacing = 6
        datesStack.alignment = .fill
        datesStack.translatesAutoresizingMaskIntoConstraints = false
        datesScroll.addSubview(datesStack)
        for day in 0..<28 {
            let button = UIButton(type: .system)
            button.tag = day
            button.accessibilityLabel = dayLabel(day)
            button.accessibilityIdentifier = "home.date.\(day)"
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.setContentCompressionResistancePriority(.required, for: .vertical)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.addTarget(self, action: #selector(selectDate(_:)), for: .touchUpInside)
            dates.append(button)
            datesStack.addArrangedSubview(button)
        }
        NSLayoutConstraint.activate([
            datesStack.leadingAnchor.constraint(equalTo: datesScroll.contentLayoutGuide.leadingAnchor),
            datesStack.trailingAnchor.constraint(equalTo: datesScroll.contentLayoutGuide.trailingAnchor),
            datesStack.topAnchor.constraint(equalTo: datesScroll.contentLayoutGuide.topAnchor),
            datesStack.bottomAnchor.constraint(equalTo: datesScroll.contentLayoutGuide.bottomAnchor),
            datesStack.heightAnchor.constraint(equalTo: datesScroll.frameLayoutGuide.heightAnchor),
        ])
        let dateHeight = datesScroll.heightAnchor.constraint(equalToConstant: 48)
        dateHeight.priority = .defaultHigh
        dateHeight.isActive = true
        datesScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        progress.accessibilityIdentifier = "home.progress"
        progress.addTarget(self, action: #selector(toggleFilter), for: .touchUpInside)
        progress.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        let top = UIStackView(arrangedSubviews: [title, datesScroll, scales, progress])
        top.axis = .vertical
        top.spacing = 6
        top.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(top)

        table.backgroundColor = .systemBackground
        table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 60
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 44
        table.sectionHeaderTopPadding = 0
        table.accessibilityIdentifier = "home.feed"
        table.keyboardDismissMode = .onDrag
        table.dataSource = self
        table.delegate = self
        table.register(TaskCell.self, forCellReuseIdentifier: TaskCell.reuseIdentifier)
        table.register(GroupHeader.self, forHeaderFooterViewReuseIdentifier: GroupHeader.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)

        scaleFeedback.textAlignment = .center
        scaleFeedback.font = .preferredFont(forTextStyle: .headline)
        scaleFeedback.adjustsFontForContentSizeCategory = true
        scaleFeedback.backgroundColor = .secondarySystemBackground
        scaleFeedback.layer.cornerRadius = 12
        scaleFeedback.layer.masksToBounds = true
        scaleFeedback.isHidden = true
        scaleFeedback.isAccessibilityElement = false
        scaleFeedback.isUserInteractionEnabled = false
        scaleFeedback.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scaleFeedback)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            top.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            top.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            top.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            table.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 8),
            table.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            scaleFeedback.centerXAnchor.constraint(equalTo: table.centerXAnchor),
            scaleFeedback.centerYAnchor.constraint(equalTo: table.centerYAnchor),
            scaleFeedback.widthAnchor.constraint(equalToConstant: 210),
            scaleFeedback.heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
        ])
    }

    private func configuration(title: String, highlighted: Bool, style: UIFont.TextStyle = .subheadline) -> UIButton.Configuration {
        var result: UIButton.Configuration = highlighted ? .filled() : .tinted()
        result.title = title
        result.baseBackgroundColor = highlighted ? .systemBlue : .secondarySystemBackground
        result.baseForegroundColor = highlighted ? .white : .label
        result.cornerStyle = .medium
        result.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
        result.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .preferredFont(forTextStyle: style)
            return outgoing
        }
        return result
    }

    private var daysInPeriod: Range<Int> {
        switch scale {
        case .day: selectedDay..<(selectedDay + 1)
        case .week: (selectedDay / 7 * 7)..<(selectedDay / 7 * 7 + 7)
        case .month: 0..<28
        }
    }

    private func updateGroups() {
        let step = scale == .month ? 7 : 1
        let period = daysInPeriod
        groups = stride(from: period.lowerBound, to: period.upperBound, by: step).map { first in
            let matching = tasks.filter { task in
                task.day >= first && task.day < first + step && (!hideCompleted || !completion.contains(task.id))
            }
            let label = scale == .month ? "Week \(first / 7 + 1)" : dayLabel(first)
            return FeedGroup(firstDay: first, label: label, tasks: matching)
        }
    }

    private func updateControls() {
        for (day, button) in dates.enumerated() {
            let isSelected = day == selectedDay
            button.configuration = configuration(title: dayLabel(day), highlighted: isSelected)
            if isSelected { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
        for (index, button) in scaleButtons.enumerated() {
            let item = FeedScale.allCases[index]
            let isSelected = item == scale
            button.configuration = configuration(title: item.label, highlighted: isSelected)
            if isSelected { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
        let periodTasks = tasks.filter { daysInPeriod.contains($0.day) }
        let done = periodTasks.filter { completion.contains($0.id) }.count
        let count = "\(done)/\(periodTasks.count)"
        let filterAction = hideCompleted ? "Show completed" : "Hide completed"
        progress.configuration = configuration(title: "\(count)  ·  \(filterAction)", highlighted: hideCompleted, style: .headline)
        progress.accessibilityLabel = filterAction
        progress.accessibilityValue = count
    }

    private func refresh(resetScroll: Bool) {
        updateControls()
        updateGroups()
        let oldOffset = table.contentOffset
        table.reloadData()
        table.layoutIfNeeded()
        if resetScroll {
            table.setContentOffset(CGPoint(x: 0, y: -table.adjustedContentInset.top), animated: false)
        } else {
            let maximum = max(-table.adjustedContentInset.top, table.contentSize.height - table.bounds.height + table.adjustedContentInset.bottom)
            table.setContentOffset(CGPoint(x: 0, y: min(oldOffset.y, maximum)), animated: false)
        }
        datesScroll.layoutIfNeeded()
        let selected = dates[selectedDay]
        if selected.frame.width > 0 {
            datesScroll.scrollRectToVisible(selected.frame.insetBy(dx: -6, dy: 0), animated: false)
        }
    }

    @objc private func selectScale(_ sender: UIButton) {
        guard let next = FeedScale(rawValue: sender.tag), next != scale else { return }
        scale = next
        refresh(resetScroll: true)
    }

    @objc private func selectDate(_ sender: UIButton) {
        changeDay(to: sender.tag)
    }

    private func changeDay(to day: Int) {
        let next = min(max(day, 0), 27)
        guard selectedDay != next else { return }
        selectedDay = next
        refresh(resetScroll: true)
    }

    @objc private func toggleFilter() {
        hideCompleted.toggle()
        refresh(resetScroll: false)
    }

    private func toggleCompletion(_ task: BenchTask) {
        if completion.contains(task.id) { completion.remove(task.id) }
        else { completion.insert(task.id) }
        refresh(resetScroll: false)
    }

    private func openDetail(_ task: BenchTask) {
        present(DetailViewController(task: task), animated: false)
    }

    private func drillDown(from firstDay: Int) {
        guard scale != .day else { return }
        scale = scale == .month ? .week : .day
        selectedDay = firstDay
        refresh(resetScroll: true)
    }

    func numberOfSections(in tableView: UITableView) -> Int { groups.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { groups[section].tasks.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let task = groups[indexPath.section].tasks[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: TaskCell.reuseIdentifier, for: indexPath) as! TaskCell
        cell.configure(task: task, completed: completion.contains(task.id), showDay: scale == .month,
                       onOpen: { [weak self] in self?.openDetail(task) },
                       onToggle: { [weak self] in self?.toggleCompletion(task) })
        return cell
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: GroupHeader.reuseIdentifier) as! GroupHeader
        let group = groups[section]
        header.configure(label: group.label, day: group.firstDay, drillable: scale != .day) { [weak self] in
            self?.drillDown(from: group.firstDay)
        }
        return header
    }

    private func configureGestures() {
        pagingPan.minimumNumberOfTouches = 1
        pagingPan.maximumNumberOfTouches = 1
        pagingPan.delegate = self
        table.addGestureRecognizer(pagingPan)
        table.panGestureRecognizer.maximumNumberOfTouches = 1
        table.panGestureRecognizer.require(toFail: pagingPan)
        pinch.delegate = self
        table.addGestureRecognizer(pinch)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pagingPan {
            let speed = pagingPan.velocity(in: table)
            return !isPinching && abs(speed.x) > abs(speed.y) * 1.3
        }
        return true
    }

    @objc private func handlePaging(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended, !isPinching else { return }
        let delta = gesture.translation(in: table)
        let velocity = gesture.velocity(in: table)
        guard abs(delta.x) > 55 || (abs(delta.x) > 20 && abs(velocity.x) > 500) else { return }
        changeDay(to: selectedDay + (delta.x < 0 ? 1 : -1))
    }

    private func targetScale(for ratio: CGFloat) -> FeedScale {
        if ratio >= 2.2 { return FeedScale(rawValue: max(0, scale.rawValue - 1)) ?? scale }
        if ratio <= 1 / 2.2 { return FeedScale(rawValue: min(2, scale.rawValue + 1)) ?? scale }
        return scale
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            isPinching = true
            pagingPan.isEnabled = false
            table.panGestureRecognizer.isEnabled = false
            scaleFeedback.isHidden = false
            scaleFeedback.text = scale.label
        case .changed:
            let target = targetScale(for: gesture.scale)
            scaleFeedback.text = target == scale ? "\(scale.label) · Pinch" : "Switch to \(target.label)"
        case .ended:
            let target = targetScale(for: gesture.scale)
            finishPinch()
            if target != scale {
                scale = target
                refresh(resetScroll: true)
            }
        case .cancelled, .failed:
            finishPinch()
        default: break
        }
    }

    private func finishPinch() {
        scaleFeedback.isHidden = true
        isPinching = false
        pagingPan.isEnabled = true
        table.panGestureRecognizer.isEnabled = true
    }
}

@MainActor
private final class TaskCell: UITableViewCell {
    static let reuseIdentifier = "task"
    private let titleButton = UIButton(type: .system)
    private let timeLabel = UILabel()
    private let checkmark = UIButton(type: .system)
    private var onOpen: (() -> Void)?
    private var onToggle: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        isAccessibilityElement = false
        backgroundColor = .systemBackground
        titleButton.contentHorizontalAlignment = .leading
        titleButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
        titleButton.titleLabel?.adjustsFontForContentSizeCategory = true
        titleButton.titleLabel?.numberOfLines = 0
        titleButton.titleLabel?.lineBreakMode = .byWordWrapping
        titleButton.setTitleColor(.label, for: .normal)
        titleButton.addTarget(self, action: #selector(open), for: .touchUpInside)
        titleButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        timeLabel.font = .preferredFont(forTextStyle: .caption1)
        timeLabel.adjustsFontForContentSizeCategory = true
        timeLabel.textColor = .secondaryLabel
        timeLabel.numberOfLines = 0
        checkmark.addTarget(self, action: #selector(toggle), for: .touchUpInside)
        checkmark.widthAnchor.constraint(equalToConstant: 44).isActive = true
        checkmark.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        let textStack = UIStackView(arrangedSubviews: [titleButton, timeLabel])
        textStack.axis = .vertical
        textStack.spacing = 2
        let row = UIStackView(arrangedSubviews: [textStack, checkmark])
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
        ])
        accessibilityElements = [titleButton, timeLabel, checkmark]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(task: BenchTask, completed: Bool, showDay: Bool, onOpen: @escaping () -> Void, onToggle: @escaping () -> Void) {
        self.onOpen = onOpen
        self.onToggle = onToggle
        titleButton.setTitle(task.title, for: .normal)
        titleButton.accessibilityIdentifier = "home.row.\(task.id)"
        titleButton.accessibilityLabel = task.title
        timeLabel.text = showDay ? "\(dayLabel(task.day)) · \(task.time)" : task.time
        timeLabel.isHidden = task.time.isEmpty && !showDay
        let image = UIImage(systemName: completed ? "checkmark.circle.fill" : "circle", withConfiguration: UIImage.SymbolConfiguration(textStyle: .title2))
        checkmark.setImage(image, for: .normal)
        checkmark.accessibilityIdentifier = "home.toggle.\(task.id)"
        checkmark.accessibilityLabel = completed ? "Mark incomplete" : "Mark complete"
        checkmark.accessibilityValue = completed ? "Completed" : "Incomplete"
    }

    @objc private func open() { onOpen?() }
    @objc private func toggle() { onToggle?() }
}

@MainActor
private final class GroupHeader: UITableViewHeaderFooterView {
    static let reuseIdentifier = "group"
    private let button = UIButton(type: .system)
    private var onTap: (() -> Void)?

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        var background = UIBackgroundConfiguration.listPlainHeaderFooter()
        background.backgroundColor = .secondarySystemBackground
        backgroundConfiguration = background
        button.contentHorizontalAlignment = .leading
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(tap), for: .touchUpInside)
        contentView.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            button.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            button.topAnchor.constraint(equalTo: contentView.topAnchor),
            button.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        isAccessibilityElement = false
        accessibilityElements = [button]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(label: String, day: Int, drillable: Bool, onTap: @escaping () -> Void) {
        self.onTap = drillable ? onTap : nil
        var configuration = UIButton.Configuration.plain()
        configuration.title = label
        configuration.contentInsets = .zero
        configuration.baseForegroundColor = .label
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .preferredFont(forTextStyle: .headline)
            return outgoing
        }
        if drillable {
            configuration.image = UIImage(systemName: "chevron.right")
            configuration.imagePlacement = .trailing
            configuration.imagePadding = 6
        }
        button.configuration = configuration
        button.accessibilityIdentifier = "home.group.\(day)"
        button.accessibilityLabel = label
        button.accessibilityTraits.insert(.header)
    }

    @objc private func tap() { onTap?() }
}

@MainActor
private final class DetailViewController: UIViewController {
    private let task: BenchTask

    init(task: BenchTask) {
        self.task = task
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let back = UIButton(type: .system)
        var buttonConfig = UIButton.Configuration.plain()
        buttonConfig.title = "Back"
        buttonConfig.image = UIImage(systemName: "chevron.left")
        buttonConfig.imagePadding = 6
        back.configuration = buttonConfig
        back.contentHorizontalAlignment = .leading
        back.accessibilityIdentifier = "home.back"
        back.addTarget(self, action: #selector(goBack), for: .touchUpInside)
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        let title = UILabel()
        title.font = .preferredFont(forTextStyle: .title1)
        title.adjustsFontForContentSizeCategory = true
        title.numberOfLines = 0
        title.text = task.title
        title.accessibilityIdentifier = "home.detail"
        title.accessibilityTraits.insert(.header)
        let time = UILabel()
        time.font = .preferredFont(forTextStyle: .body)
        time.adjustsFontForContentSizeCategory = true
        time.text = task.time
        let column = UIStackView(arrangedSubviews: [back, title, time])
        column.axis = .vertical
        column.spacing = 16
        column.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(column)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            column.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            column.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
        ])
    }

    @objc private func goBack() { dismiss(animated: false) }
}
