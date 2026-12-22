import Foundation

public enum TaskQuadrant: String, Codable, Equatable, Hashable, CaseIterable {
    case importantUrgent
    case importantNotUrgent
    case notImportantUrgent
    case notImportantNotUrgent
}

public enum TaskViewMode: String, Codable, Equatable, CaseIterable {
    case hidden
    case panel
    case list
}

public struct TaskItem: Codable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    public var quadrant: TaskQuadrant
    public var completed: Bool

    public init(id: UUID = UUID(), title: String, quadrant: TaskQuadrant, completed: Bool = false) {
        self.id = id
        self.title = title
        self.quadrant = quadrant
        self.completed = completed
    }
}

public struct TaskGroup: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var tasks: [TaskItem]

    public init(id: UUID = UUID(), name: String, tasks: [TaskItem] = []) {
        self.id = id
        self.name = name
        self.tasks = tasks
    }

    public func tasks(in quadrant: TaskQuadrant) -> [TaskItem] {
        tasks.filter { $0.quadrant == quadrant }
    }

    public var activeCount: Int {
        tasks.filter { !$0.completed }.count
    }

    /// List order: quadrant order, unfinished before finished, then insertion order.
    public var listOrderedTasks: [TaskItem] {
        let order = Dictionary(uniqueKeysWithValues: TaskQuadrant.allCases.enumerated().map { ($0.element, $0.offset) })
        return tasks.enumerated()
            .sorted { lhs, rhs in
                let lq = order[lhs.element.quadrant] ?? 0
                let rq = order[rhs.element.quadrant] ?? 0
                if lq != rq { return lq < rq }
                if lhs.element.completed != rhs.element.completed { return !lhs.element.completed }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
