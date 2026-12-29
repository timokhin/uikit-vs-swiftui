import Foundation
let tasks = BenchFixture.tasks
precondition(tasks.count == 1120 && Set(tasks.map(\.id)).count == 1120)
precondition(tasks.filter(\.completed).count == 392)
var counts = Array(repeating: 0, count: 4)
for day in 0..<28 {
    let group = tasks.filter { $0.day == day }
    precondition(group.count == 40 && group.filter(\.completed).count == 14)
    for (index, task) in group.enumerated() {
        let n = index % 4
        let actual = task.description?.components(separatedBy: "\n") ?? []
        precondition(actual.count == n)
        precondition((task.description == nil) == (n == 0))
        for (i, line) in actual.enumerated() {
            precondition(line == String(format: "Note %02d.%02d.%d", day + 1, index + 1, i + 1))
        }
        counts[n] += 1
    }
}
precondition(counts == [280,280,280,280])
print("PASS: 1120 unique tasks; 14/40 per day; 392/1120 overall; nil/1/2/3 description lines 280 each; every description line exact.")
