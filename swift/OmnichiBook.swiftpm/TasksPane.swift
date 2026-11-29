import SwiftUI

struct TasksPane: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    @Binding var kind: PaneKind
    @State private var query = ""
    @State private var newTitles: [String: String] = [:]
    @State private var showNameAlert = false
    @State private var renameTarget: String? = nil
    @State private var nameText = ""
    @State private var deleteTarget: String? = nil

    private var openTasks: [TaskItem] {
        let t = DateUtil.today()
        var arr = store.data.tasks.filter { !$0.done }
        switch pane.taskFilter {
        case .all: break
        case .today: arr = arr.filter { ($0.due ?? "9999") <= t }
        case .unscheduled: arr = arr.filter { !$0.isScheduled }
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            arr = arr.filter { ($0.title + " " + $0.note).lowercased().contains(q) }
        }
        return arr
    }

    private func sorted(_ arr: [TaskItem]) -> [TaskItem] {
        arr.sorted { a, b in
            let da = a.due ?? "9999", db = b.due ?? "9999"
            if da != db { return da < db }
            let sa = a.start ?? "99", sb = b.start ?? "99"
            if sa != sb { return sa < sb }
            let pa = a.prio == 0 ? 9 : a.prio, pb = b.prio == 0 ? 9 : b.prio
            if pa != pb { return pa < pb }
            return a.created < b.created
        }
    }

    var body: some View {
        let tasks = openTasks
        let doneTasks = store.data.tasks.filter { $0.done }.sorted { ($0.doneAt ?? "") > ($1.doneAt ?? "") }
        VStack(spacing: 0) {
            PaneHeader(kind: $kind) {
                Button {
                    ui.sheet = .task(TaskItem(), true)
                } label: { CircleIcon(systemName: "plus") }
                .buttonStyle(.plain)
            }
            PaneTitle(small: "TASKS", big: "タスク")
            HStack(spacing: 8) {
                Picker("", selection: $pane.taskFilter) {
                    ForEach(TaskFilter.allCases) { f in Text(f.label).tag(f) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 240)
                TextField("検索", text: $query)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 4)

            List {
                ForEach(store.data.lists + [""], id: \.self) { listName in
                    let items = sorted(tasks.filter { $0.list == listName })
                    Section {
                        ForEach(items) { t in
                            TaskRow(task: t)
                        }
                        if items.isEmpty && listName.isEmpty {
                            Text("ここにタスクを追加・ドラッグ")
                                .font(.caption).foregroundStyle(Color.secondary)
                        }
                        HStack {
                            Image(systemName: "plus").foregroundStyle(Color.secondary)
                            let titleBinding = Binding(
                                get: { newTitles[listName] ?? "" },
                                set: { newTitles[listName] = $0 }
                            )
                            TextField("タスクを追加", text: titleBinding)
                                .submitLabel(.done)
                                .onSubmit { addTask(to: listName) }
                            AssistButtons(text: titleBinding)
                            if !(newTitles[listName] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                                Button("追加") { addTask(to: listName) }
                                    .buttonStyle(.borderless)
                                    .font(.system(size: 14, weight: .semibold))
                            }
                        }
                    } header: {
                        HStack {
                            Text(listName.isEmpty ? "未分類" : listName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.primary)
                            if !items.isEmpty {
                                Text("\(items.count)").font(.caption).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if !listName.isEmpty {
                                Menu {
                                    Button {
                                        renameTarget = listName
                                        nameText = listName
                                        showNameAlert = true
                                    } label: { Label("名前を変更", systemImage: "pencil") }
                                    Button(role: .destructive) {
                                        deleteTarget = listName
                                    } label: { Label("カテゴリを削除", systemImage: "trash") }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.secondary)
                                        .frame(width: 32, height: 24)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .dropDestination(for: String.self) { payload, _ in
                            guard let first = payload.first else { return false }
                            store.moveTask(first, toList: listName)
                            return true
                        }
                    }
                }

                Section {
                    Button {
                        renameTarget = nil
                        nameText = ""
                        showNameAlert = true
                    } label: {
                        Label("カテゴリを追加", systemImage: "folder.badge.plus")
                    }
                }

                if pane.showDone {
                    Section {
                        ForEach(doneTasks) { t in TaskRow(task: t) }
                        if !doneTasks.isEmpty {
                            Button("完了済みをすべて削除", role: .destructive) {
                                store.data.tasks.removeAll { $0.done }
                            }
                        }
                    } header: {
                        Text("完了済み").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.primary)
                    }
                }
            }
            .listStyle(.plain)
            .alert(renameTarget == nil ? "カテゴリを追加" : "カテゴリ名を変更", isPresented: $showNameAlert) {
                TextField("カテゴリ名", text: $nameText)
                Button("キャンセル", role: .cancel) {}
                Button("保存") {
                    if let old = renameTarget {
                        store.renameList(old, to: nameText)
                    } else {
                        store.addList(nameText)
                    }
                }
            }
            .confirmationDialog(
                "カテゴリ「\(deleteTarget ?? "")」を削除しますか？",
                isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
                titleVisibility: .visible
            ) {
                Button("削除（中のタスクは未分類へ）", role: .destructive) {
                    if let t = deleteTarget { store.deleteList(t) }
                    deleteTarget = nil
                }
            }

            HStack(spacing: 10) {
                Text("タスクを長押ししてカレンダーへドラッグ")
                    .font(.system(size: 11)).foregroundStyle(Color.secondary)
                Spacer()
                Button("完了済み \(doneTasks.count) \(pane.showDone ? "▴" : "›")") { pane.showDone.toggle() }
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
                Button { ui.sheet = .settings } label: { Image(systemName: "gearshape") }
                    .foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private func addTask(to listName: String) {
        let title = (newTitles[listName] ?? "").trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let due: String? = pane.taskFilter == .today ? DateUtil.today() : nil
        store.upsert(TaskItem(title: title, list: listName, due: due))
        newTitles[listName] = ""
    }
}

struct TaskRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    let task: TaskItem

    private var prioColor: Color {
        switch task.prio {
        case 1: return .red
        case 2: return .orange
        case 3: return .blue
        default: return .secondary
        }
    }

    private var meta: (String, Bool)? {
        if task.isScheduled, let d = DateUtil.date(task.due) {
            return ("🗓 \(DateUtil.md(d))(\(DateUtil.dow(d))) \(task.start ?? "") – \(task.end ?? "")", false)
        }
        if let due = task.due {
            return ("期限 \(DateUtil.friendly(due))", !task.done && due < DateUtil.today())
        }
        return nil
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                withAnimation { store.toggleTask(task.id) }
            } label: {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21))
                    .foregroundStyle(task.done ? Color.secondary : prioColor)
            }
            .buttonStyle(.borderless)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .strikethrough(task.done)
                    .foregroundStyle(task.done ? Color.secondary : Color.primary)
                if let m = meta {
                    Text(m.0 + (task.repeatRule != nil ? " 🔁" : "") + (task.note.isEmpty ? "" : " 📝"))
                        .font(.system(size: 11))
                        .foregroundStyle(m.1 ? Color.red : Color.secondary)
                }
            }
            Spacer(minLength: 4)
            if task.due != nil {
                Button {
                    ui.jump(to: task, from: pane)
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 30, height: 26)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { ui.sheet = .task(task, false) }
        .draggable("task:" + task.id) {
            Text(task.title)
                .font(.system(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemBackground)))
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { store.deleteTask(task.id) } label: { Label("削除", systemImage: "trash") }
        }
    }
}
