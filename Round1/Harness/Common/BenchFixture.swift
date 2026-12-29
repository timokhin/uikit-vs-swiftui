import Foundation

struct BenchTask: Identifiable, Equatable {
    let id: String
    let day: Int
    let title: String
    let time: String
    var completed: Bool
}

enum BenchFixture {
    static let tasks: [BenchTask] = {
        var tasks: [BenchTask] = []
        tasks.reserveCapacity(1120)
        for day in 0..<28 {
            for index in 0..<40 {
                let task = BenchTask(
                id: String(format: "d%02d-t%02d", day, index),
                day: day,
                title: String(format: "Task %02d.%02d", day + 1, index + 1),
                time: String(format: "%02d:%02d", 8 + index / 4, (index % 4) * 15),
                completed: index % 3 == 0
                )
                tasks.append(task)
            }
        }
        return tasks
    }()
}
