import Foundation

struct BenchTask: Identifiable, Equatable {
    let id: String
    let day: Int
    let title: String
    let time: String
    let description: String?
    var completed: Bool
}

enum BenchFixture {
    static let tasks: [BenchTask] = {
        var tasks: [BenchTask] = []
        tasks.reserveCapacity(1120)
        for day in 0..<28 {
            for index in 0..<40 {
                let lineCount = index % 4
                let description: String? = lineCount == 0 ? nil : (1...lineCount).map { line in
                    String(format: "Note %02d.%02d.%d", day + 1, index + 1, line)
                }.joined(separator: "\n")
                tasks.append(BenchTask(
                    id: String(format: "d%02d-t%02d", day, index),
                    day: day,
                    title: String(format: "Task %02d.%02d", day + 1, index + 1),
                    time: String(format: "%02d:%02d", 8 + index / 4, (index % 4) * 15),
                    description: description,
                    completed: index % 3 == 0
                ))
            }
        }
        return tasks
    }()
}
