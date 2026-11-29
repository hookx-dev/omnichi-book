import SwiftUI
import UniformTypeIdentifiers

// MARK: - 予定の追加・編集

struct EventEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var ev: EventItem
    let isNew: Bool
    @State private var asTask = false
    @State private var taskList = ""
    @State private var confirmDelete = false

    private var dateBinding: Binding<Date> {
        Binding(get: { DateUtil.date(ev.date) ?? Date() },
                set: { ev.date = DateUtil.ymd($0) })
    }
    private var startBinding: Binding<Date> {
        Binding(get: { DateUtil.timeDate(ev.start) },
                set: { newValue in
                    let dur = max(DateUtil.toMin(ev.end) - DateUtil.toMin(ev.start), 15)
                    ev.start = DateUtil.timeString(newValue)
                    ev.end = DateUtil.fromMin(DateUtil.toMin(ev.start) + dur)
                })
    }
    private var kindBinding: Binding<Int> {   // 0:時間指定 1:終日 2:連日
        Binding(get: { ev.allDay ? (ev.endDate != nil ? 2 : 1) : 0 },
                set: { k in
                    switch k {
                    case 0: ev.allDay = false; ev.endDate = nil
                    case 1: ev.allDay = true; ev.endDate = nil
                    default:
                        ev.allDay = true
                        if ev.endDate == nil, let d = DateUtil.date(ev.date) {
                            ev.endDate = DateUtil.ymd(DateUtil.addDays(d, 1))
                        }
                    }
                })
    }
    private var endDateBinding: Binding<Date> {
        Binding(get: { DateUtil.date(ev.endDate) ?? DateUtil.addDays(DateUtil.date(ev.date) ?? Date(), 1) },
                set: { ev.endDate = DateUtil.ymd($0) })
    }
    private var endBinding: Binding<Date> {
        Binding(get: { DateUtil.timeDate(ev.end) },
                set: { ev.end = DateUtil.timeString($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                if isNew {
                    Picker("種類", selection: $asTask) {
                        Text("予定").tag(false)
                        Text("タスク").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    HStack {
                        TextField("タイトル", text: $ev.title)
                        AssistButtons(text: $ev.title)
                    }
                    Picker("種類", selection: kindBinding) {
                        Text("時間指定").tag(0)
                        Text("終日").tag(1)
                        Text("連日").tag(2)
                    }
                    .pickerStyle(.segmented)
                    DatePicker(ev.endDate != nil ? "開始日" : "日付", selection: dateBinding, displayedComponents: .date)
                    if ev.endDate != nil {
                        DatePicker("終了日", selection: endDateBinding, in: (DateUtil.date(ev.date) ?? Date())..., displayedComponents: .date)
                    }
                    if !ev.allDay {
                        DatePicker("開始", selection: startBinding, displayedComponents: .hourAndMinute)
                        DatePicker("終了", selection: endBinding, displayedComponents: .hourAndMinute)
                    }
                }
                Section {
                    if asTask {
                        Picker("カテゴリ", selection: $taskList) {
                            Text("未分類").tag("")
                            ForEach(store.data.lists, id: \.self) { Text($0).tag($0) }
                        }
                    } else {
                        HStack(spacing: 12) {
                            Text("色")
                            Spacer()
                            ForEach(eventColors, id: \.self) { c in
                                Circle().fill(Color(hex: c))
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: ev.color == c ? 2 : 0).padding(-3))
                                    .onTapGesture { ev.color = c }
                            }
                        }
                    }
                    HStack(alignment: .top) {
                        TextField("メモ", text: $ev.note, axis: .vertical)
                            .lineLimit(2...6)
                        AssistButtons(text: $ev.note)
                    }
                }
                if !isNew {
                    Section {
                        Button("この予定を削除", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "新規" : "予定を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(ev.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("この予定を削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive) {
                    store.deleteEvent(ev.id)
                    dismiss()
                }
            }
        }
    }

    private func save() {
        var e = ev
        e.title = e.title.trimmingCharacters(in: .whitespaces)
        if let end = e.endDate, end <= e.date { e.endDate = nil }
        if DateUtil.toMin(e.end) <= DateUtil.toMin(e.start) {
            e.end = DateUtil.fromMin(DateUtil.toMin(e.start) + 30)
        }
        if asTask {
            var t = TaskItem(title: e.title, list: taskList, due: e.date)
            e.endDate = nil
            t.note = e.note
            if !e.allDay {
                t.start = e.start
                t.end = e.end
            }
            store.upsert(t)
        } else {
            store.upsert(e)
        }
        dismiss()
    }
}

// MARK: - タスクの追加・編集

struct TaskEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var task: TaskItem
    let isNew: Bool
    @State private var hasDate = false
    @State private var hasTime = false
    @State private var day = Date()
    @State private var start = DateUtil.timeDate("09:00")
    @State private var end = DateUtil.timeDate("10:00")
    @State private var confirmDelete = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("やること", text: $task.title)
                        AssistButtons(text: $task.title)
                    }
                    Picker("カテゴリ", selection: $task.list) {
                        Text("未分類").tag("")
                        ForEach(store.data.lists, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("優先度", selection: $task.prio) {
                        Text("なし").tag(0)
                        Text("高").tag(1)
                        Text("中").tag(2)
                        Text("低").tag(3)
                    }
                }
                Section {
                    Toggle("日付（期限 / 取り組む日）", isOn: $hasDate)
                    if hasDate {
                        DatePicker("日付", selection: $day, displayedComponents: .date)
                        Toggle("時間を決めて予定にする", isOn: $hasTime)
                        if hasTime {
                            DatePicker("開始", selection: $start, displayedComponents: .hourAndMinute)
                            DatePicker("終了", selection: $end, displayedComponents: .hourAndMinute)
                        }
                        Picker("繰り返し", selection: Binding(
                            get: { task.repeatRule ?? "" },
                            set: { task.repeatRule = $0.isEmpty ? nil : $0 }
                        )) {
                            Text("しない").tag("")
                            Text("毎日").tag("daily")
                            Text("毎週").tag("weekly")
                            Text("毎月").tag("monthly")
                            Text("毎年").tag("yearly")
                        }
                    }
                }
                Section {
                    HStack(alignment: .top) {
                        TextField("メモ", text: $task.note, axis: .vertical)
                            .lineLimit(2...6)
                        AssistButtons(text: $task.note)
                    }
                }
                if !isNew {
                    Section {
                        Button("このタスクを削除", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "タスクを追加" : "タスクを編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(task.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("このタスクを削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive) {
                    store.deleteTask(task.id)
                    dismiss()
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let d = DateUtil.date(task.due) {
                    hasDate = true
                    day = d
                }
                if let s = task.start, let e = task.end {
                    hasTime = true
                    start = DateUtil.timeDate(s)
                    end = DateUtil.timeDate(e)
                }
            }
        }
    }

    private func save() {
        var t = task
        t.title = t.title.trimmingCharacters(in: .whitespaces)
        if hasDate {
            t.due = DateUtil.ymd(day)
            if hasTime {
                let s = DateUtil.timeString(start)
                var e = DateUtil.timeString(end)
                if DateUtil.toMin(e) <= DateUtil.toMin(s) { e = DateUtil.fromMin(DateUtil.toMin(s) + 30) }
                t.start = s
                t.end = e
            } else {
                t.start = nil
                t.end = nil
            }
        } else {
            t.due = nil
            t.start = nil
            t.end = nil
            t.repeatRule = nil
        }
        store.upsert(t)
        dismiss()
    }
}

// MARK: - 設定

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var newList = ""
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(store.data.lists, id: \.self) { name in
                        Text(name)
                    }
                    .onDelete { idx in
                        let names = idx.map { store.data.lists[$0] }
                        for n in names { store.deleteList(n) }
                    }
                    .onMove { from, to in
                        store.data.lists.move(fromOffsets: from, toOffset: to)
                    }
                    HStack {
                        TextField("新しいカテゴリ名", text: $newList)
                            .onSubmit(addList)
                        AssistButtons(text: $newList)
                        Button("追加", action: addList)
                            .disabled(newList.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("タスクのカテゴリ")
                } footer: {
                    Text("左にスワイプで削除（中のタスクは「未分類」へ）。右上の「編集」で並べ替えできます。")
                }

                Section {
                    ShareLink(item: store.exportURL()) {
                        Label("バックアップを書き出す", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        importing = true
                    } label: {
                        Label("バックアップを読み込む", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("バックアップ")
                } footer: {
                    Text("予定 \(store.data.events.count)件・タスク \(store.data.tasks.count)件・メモ \(store.data.memos.count)件。Web版で書き出したバックアップ（.json）も読み込めます（Web版の手書きは引き継がれません）。読み込むと今のデータは置き換わります。")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                switch result {
                case .success(let url):
                    do { message = try store.importBackup(from: url) }
                    catch { message = "読み込めませんでした：\(error.localizedDescription)" }
                case .failure(let error):
                    message = "読み込めませんでした：\(error.localizedDescription)"
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
    }

    private func addList() {
        let n = newList.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !store.data.lists.contains(n) else { return }
        store.data.lists.append(n)
        newList = ""
    }
}
