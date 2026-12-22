import XCTest
@testable import FishCore

final class TaskBoardTests: XCTestCase {
    func testGroupFiltersTasksByQuadrantAndCountsActive() {
        let group = TaskGroup(name: "工作", tasks: [
            TaskItem(title: "修复线上问题", quadrant: .importantUrgent),
            TaskItem(title: "规划下季度", quadrant: .importantNotUrgent),
            TaskItem(title: "回邮件", quadrant: .notImportantUrgent, completed: true),
            TaskItem(title: "整理桌面", quadrant: .notImportantNotUrgent),
        ])
        XCTAssertEqual(group.tasks(in: .importantUrgent).map(\.title), ["修复线上问题"])
        XCTAssertEqual(group.tasks(in: .importantNotUrgent).map(\.title), ["规划下季度"])
        XCTAssertEqual(group.tasks(in: .notImportantUrgent).map(\.title), ["回邮件"])
        XCTAssertEqual(group.tasks(in: .notImportantNotUrgent).map(\.title), ["整理桌面"])
        XCTAssertEqual(group.activeCount, 3)
    }

    func testListOrderUsesQuadrantThenCompletionThenInsertion() {
        let group = TaskGroup(name: "工作", tasks: [
            TaskItem(title: "不重要 A", quadrant: .notImportantNotUrgent),
            TaskItem(title: "重要紧急 完成", quadrant: .importantUrgent, completed: true),
            TaskItem(title: "重要紧急 未完成", quadrant: .importantUrgent),
            TaskItem(title: "重要不紧急", quadrant: .importantNotUrgent),
            TaskItem(title: "重要紧急 未完成 2", quadrant: .importantUrgent),
            TaskItem(title: "不重要 B", quadrant: .notImportantNotUrgent),
        ])
        XCTAssertEqual(group.listOrderedTasks.map(\.title), [
            "重要紧急 未完成",
            "重要紧急 未完成 2",
            "重要紧急 完成",
            "重要不紧急",
            "不重要 A",
            "不重要 B",
        ])
    }

    func testTaskGroupRoundTrip() throws {
        let group = TaskGroup(name: "生活", tasks: [
            TaskItem(title: "买菜", quadrant: .notImportantUrgent),
            TaskItem(title: "体检", quadrant: .importantNotUrgent, completed: true),
        ])
        let data = try JSONEncoder().encode(group)
        XCTAssertEqual(try JSONDecoder().decode(TaskGroup.self, from: data), group)
    }

    func testTaskViewModeValues() throws {
        for mode in [TaskViewMode.hidden, .panel, .list] {
            let data = try JSONEncoder().encode(mode)
            XCTAssertEqual(try JSONDecoder().decode(TaskViewMode.self, from: data), mode)
        }
    }
}
