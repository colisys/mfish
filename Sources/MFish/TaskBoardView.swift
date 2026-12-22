import FishCore
import SwiftUI

extension TaskQuadrant {
    var title: String {
        switch self {
        case .importantUrgent: return "重要且紧急"
        case .importantNotUrgent: return "重要不紧急"
        case .notImportantUrgent: return "紧急不重要"
        case .notImportantNotUrgent: return "不重要不紧急"
        }
    }

    var shortTitle: String {
        switch self {
        case .importantUrgent: return "重要紧急"
        case .importantNotUrgent: return "重要不紧急"
        case .notImportantUrgent: return "紧急不重要"
        case .notImportantNotUrgent: return "不重要不紧急"
        }
    }

    var color: Color {
        switch self {
        case .importantUrgent: return .red
        case .importantNotUrgent: return .orange
        case .notImportantUrgent: return .blue
        case .notImportantNotUrgent: return .secondary
        }
    }
}

private enum GroupAlert: Identifiable {
    case add
    case rename(TaskGroup)
    case delete(TaskGroup)

    var id: String {
        switch self {
        case .add: return "add"
        case .rename(let group): return "rename-\(group.id)"
        case .delete(let group): return "delete-\(group.id)"
        }
    }
}

struct TaskBoardView: View {
    @ObservedObject var model: AppModel
    @State private var selectedGroupID: UUID?
    @State private var activeAlert: GroupAlert?
    @State private var alertText = ""

    private var selectedGroup: TaskGroup? {
        if let selectedGroupID,
           let group = model.config.taskGroups.first(where: { $0.id == selectedGroupID }) {
            return group
        }
        return model.config.taskGroups.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            groupTabs
            Divider()
            if let group = selectedGroup {
                if model.config.taskViewMode == .panel {
                    QuadrantBoard(model: model, groupID: group.id)
                } else {
                    TaskListView(model: model, group: group)
                }
            } else {
                emptyGroups
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(alertTitle, isPresented: alertPresented) {
            if isDeleteAlert {
                Button("删除", role: .destructive) { confirmAlert() }
                Button("取消", role: .cancel) { activeAlert = nil }
            } else {
                TextField("分组名称", text: $alertText)
                Button(confirmButtonTitle) { confirmAlert() }
                Button("取消", role: .cancel) { activeAlert = nil }
            }
        } message: {
            if case .delete(let group) = activeAlert {
                Text("将同时删除「\(group.name)」中的全部任务。")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Label("任务", systemImage: "checklist")
                .font(.headline)
                .foregroundStyle(Color.accentColor)
            Spacer()
            if let group = selectedGroup {
                Menu {
                    Button("重命名…") { beginRename(group) }
                    Divider()
                    Button("删除分组", role: .destructive) { activeAlert = .delete(group) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("分组操作")
            }
            Button { beginAdd() } label: {
                Image(systemName: "plus.circle")
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .help("新建分组")
        }
    }

    private var groupTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.config.taskGroups) { group in
                    groupChip(group)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func groupChip(_ group: TaskGroup) -> some View {
        let selected = selectedGroup?.id == group.id
        return Button {
            selectedGroupID = group.id
        } label: {
            HStack(spacing: 4) {
                Text(group.name).lineLimit(1)
                if group.activeCount > 0 {
                    Text("\(group.activeCount)")
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(selected ? 0.25 : 0.12), in: Capsule())
                }
            }
            .font(.caption.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("重命名…") { beginRename(group) }
            Button("删除分组", role: .destructive) { activeAlert = .delete(group) }
        }
    }

    private var emptyGroups: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("还没有任务分组")
                .font(.callout).foregroundStyle(.secondary)
            Button("新建分组") { beginAdd() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var alertPresented: Binding<Bool> {
        Binding(get: { activeAlert != nil }, set: { if !$0 { activeAlert = nil } })
    }

    private var alertTitle: String {
        switch activeAlert {
        case .add: return "新建分组"
        case .rename: return "重命名分组"
        case .delete: return "删除分组"
        case nil: return ""
        }
    }

    private var confirmButtonTitle: String {
        if case .add = activeAlert { return "创建" }
        return "保存"
    }

    private var isDeleteAlert: Bool {
        if case .delete = activeAlert { return true }
        return false
    }

    private func beginAdd() {
        alertText = ""
        activeAlert = .add
    }

    private func beginRename(_ group: TaskGroup) {
        alertText = group.name
        activeAlert = .rename(group)
    }

    private func confirmAlert() {
        defer { activeAlert = nil }
        switch activeAlert {
        case .add:
            selectedGroupID = model.addTaskGroup(name: alertText)
        case .rename(let group):
            model.renameTaskGroup(group.id, name: alertText)
        case .delete(let group):
            model.deleteTaskGroup(group.id)
            if selectedGroupID == group.id { selectedGroupID = nil }
        case nil:
            break
        }
    }
}

private struct QuadrantBoard: View {
    @ObservedObject var model: AppModel
    let groupID: UUID

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        GeometryReader { proxy in
            let rowHeight = max(150, (proxy.size.height - 10) / 2)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(TaskQuadrant.allCases, id: \.self) { quadrant in
                    QuadrantCard(model: model, groupID: groupID, quadrant: quadrant)
                        .frame(height: rowHeight)
                }
            }
        }
    }
}

private struct QuadrantCard: View {
    @ObservedObject var model: AppModel
    let groupID: UUID
    let quadrant: TaskQuadrant
    @State private var draft = ""

    private var tasks: [TaskItem] {
        model.config.taskGroups.first(where: { $0.id == groupID })?.tasks(in: quadrant) ?? []
    }

    private var activeCount: Int {
        tasks.filter { !$0.completed }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Circle()
                    .fill(quadrant.color)
                    .frame(width: 7, height: 7)
                Text(quadrant.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(activeCount)/\(tasks.count)")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .help("未完成 / 全部")
            }
            if tasks.isEmpty {
                Text("暂无任务")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(tasks) { task in
                            TaskRow(model: model, groupID: groupID, task: task, showsQuadrant: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            TextField("添加任务…", text: $draft)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.caption)
                .onSubmit(addTask)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(quadrant.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(quadrant.color.opacity(0.25), lineWidth: 1)
        }
    }

    private func addTask() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        model.addTask(title: title, quadrant: quadrant, groupID: groupID)
        draft = ""
    }
}

private struct TaskListView: View {
    @ObservedObject var model: AppModel
    let group: TaskGroup
    @State private var draft = ""
    @State private var draftQuadrant: TaskQuadrant = .importantNotUrgent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if group.tasks.isEmpty {
                        Text("还没有任务，在下方添加第一条吧。")
                            .font(.callout).foregroundStyle(.secondary)
                            .padding(.vertical, 10)
                    } else {
                        ForEach(group.listOrderedTasks) { task in
                            TaskRow(model: model, groupID: group.id, task: task, showsQuadrant: true)
                                .padding(.vertical, 4)
                            Divider().opacity(0.5)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 4)
            }
            Divider()
            addBar
        }
    }

    private var addBar: some View {
        HStack(spacing: 6) {
            Picker("", selection: $draftQuadrant) {
                ForEach(TaskQuadrant.allCases, id: \.self) { quadrant in
                    Text(quadrant.shortTitle).tag(quadrant)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(width: 104)
            TextField("添加任务…", text: $draft)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .onSubmit(addTask)
            Button("添加", action: addTask)
                .controlSize(.small)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func addTask() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        model.addTask(title: title, quadrant: draftQuadrant, groupID: group.id)
        draft = ""
    }
}

private struct TaskRow: View {
    @ObservedObject var model: AppModel
    let groupID: UUID
    let task: TaskItem
    let showsQuadrant: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Button {
                model.setTaskCompleted(groupID: groupID, taskID: task.id, completed: !task.completed)
            } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(task.completed ? Color.accentColor : Color.primary.opacity(0.45))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(task.completed ? "标记为未完成" : "标记为完成")
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.caption)
                    .strikethrough(task.completed)
                    .foregroundStyle(task.completed ? Color.primary.opacity(0.45) : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if showsQuadrant {
                    Text(task.quadrant.shortTitle)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(task.quadrant.color)
                }
            }
            Spacer(minLength: 0)
            Button {
                model.deleteTask(groupID: groupID, taskID: task.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("删除任务")
        }
    }
}
