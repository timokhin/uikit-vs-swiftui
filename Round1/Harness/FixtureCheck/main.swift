import Foundation
let tasks = BenchFixture.tasks
precondition(tasks.count == 1120)
precondition(Set(tasks.map(\.id)).count == 1120)
precondition(tasks.filter(\.completed).count == 392)
for day in 0..<28 {
    let group = tasks.filter { $0.day == day }
    precondition(group.count == 40)
    precondition(group.filter(\.completed).count == 14)
    precondition(group.first?.id == String(format: "d%02d-t00", day))
}
print("PASS: 1120 unique task IDs; 28 days; each day 40 total / 14 completed; month 392/1120.")
