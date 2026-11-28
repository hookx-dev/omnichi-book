import SwiftUI

// MARK: - 日付・時刻のヘルパー

enum DateUtil {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ja_JP")
        c.firstWeekday = 1 // 日曜始まり
        return c
    }()

    private static let ymdFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let hmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    static let dowNames = ["日", "月", "火", "水", "木", "金", "土"]
    static let monthNames = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
                             "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]

    static func ymd(_ d: Date) -> String { ymdFormatter.string(from: d) }
    static func date(_ s: String?) -> Date? {
        guard let s = s, !s.isEmpty else { return nil }
        return ymdFormatter.date(from: s)
    }
    static func today() -> String { ymd(Date()) }
    static func addDays(_ d: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: d) ?? d }
    static func addMonths(_ d: Date, _ n: Int) -> Date { cal.date(byAdding: .month, value: n, to: d) ?? d }

    /// その週の日曜日
    static func weekStart(_ d: Date) -> Date {
        let wd = cal.component(.weekday, from: d) // 日=1, 月=2 ...
        return cal.startOfDay(for: addDays(d, -(wd - 1)))
    }

    /// その月の1日
    static func firstOfMonth(_ d: Date) -> Date {
        let c = cal.dateComponents([.year, .month], from: d)
        return cal.date(from: c) ?? cal.startOfDay(for: d)
    }

    static func toMin(_ t: String) -> Int {
        let p = t.split(separator: ":").compactMap { Int($0) }
        return p.count >= 2 ? p[0] * 60 + p[1] : 0
    }
    static func fromMin(_ m: Int) -> String {
        let c = max(0, min(1439, m))
        return String(format: "%02d:%02d", c / 60, c % 60)
    }
    static func timeDate(_ t: String) -> Date {
        let m = toMin(t)
        return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }
    static func timeString(_ d: Date) -> String { hmFormatter.string(from: d) }

    static func day(_ d: Date) -> Int { cal.component(.day, from: d) }
    static func month(_ d: Date) -> Int { cal.component(.month, from: d) }
    static func year(_ d: Date) -> Int { cal.component(.year, from: d) }
    static func dow(_ d: Date) -> String { dowNames[cal.component(.weekday, from: d) - 1] }
    static func isSunday(_ d: Date) -> Bool { cal.component(.weekday, from: d) == 1 }
    static func md(_ d: Date) -> String { "\(month(d))/\(day(d))" }

    static func friendly(_ s: String?) -> String {
        guard let s = s, let d = date(s) else { return "" }
        let t = today()
        if s == t { return "今日" }
        if s == ymd(addDays(Date(), 1)) { return "明日" }
        if s == ymd(addDays(Date(), -1)) { return "昨日" }
        return "\(md(d))(\(dow(d)))"
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0x4F7CFF
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}

let eventColors = ["#4F7CFF", "#34A853", "#FF9F0A", "#E5484D", "#AF52DE", "#8E8E93"]

// MARK: - 読み込み用の小さなヘルパー（Web版のデータも読めるように）

extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        if let v = try? decodeIfPresent(T.self, forKey: key) { return v }
        return fallback
    }
    func text(_ key: Key) -> String? {
        if let v = try? decodeIfPresent(String.self, forKey: key), !v.isEmpty { return v }
        return nil
    }
}

func nowMillis() -> Double { Date().timeIntervalSince1970 * 1000 }

// MARK: - データ

struct TaskItem: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String = ""
    var list: String = ""
    var note: String = ""
    var prio: Int = 0          // 0なし 1高 2中 3低
    var done: Bool = false
    var doneAt: String? = nil
    var due: String? = nil     // yyyy-MM-dd
    var start: String? = nil   // HH:mm
    var end: String? = nil
    var repeatRule: String? = nil // daily / weekly / monthly / yearly
    var created: Double = nowMillis()

    var isScheduled: Bool { due != nil && start != nil && end != nil }

    enum CodingKeys: String, CodingKey {
        case id, title, list, note, prio, done, doneAt, due, start, end, created
        case repeatRule = "repeat"
    }

    init(title: String = "", list: String = "", due: String? = nil) {
        self.title = title
        self.list = list
        self.due = due
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.text(.id) ?? UUID().uuidString
        title = c.value(.title, "")
        list = c.value(.list, "")
        note = c.value(.note, "")
        prio = c.value(.prio, 0)
        done = c.value(.done, false)
        doneAt = c.text(.doneAt)
        due = c.text(.due)
        start = c.text(.start)
        end = c.text(.end)
        repeatRule = c.text(.repeatRule)
        created = c.value(.created, nowMillis())
        if due == nil { start = nil; end = nil }
        if start != nil && end == nil, let s = start { end = DateUtil.fromMin(DateUtil.toMin(s) + 60) }
    }
}

struct EventItem: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String = ""
    var date: String = DateUtil.today()
    var start: String = "09:00"
    var end: String = "10:00"
    var allDay: Bool = false
    var endDate: String? = nil   // 連日のときの最終日
    var color: String = eventColors[0]
    var note: String = ""

    var lastDate: String { endDate ?? date }
    func covers(_ day: String) -> Bool { date <= day && day <= lastDate }

    enum CodingKeys: String, CodingKey { case id, title, date, start, end, allDay, endDate, color, note }

    init(date: String = DateUtil.today(), start: String = "09:00", allDay: Bool = false) {
        self.date = date
        self.start = start
        self.end = DateUtil.fromMin(DateUtil.toMin(start) + 60)
        self.allDay = allDay
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.text(.id) ?? UUID().uuidString
        title = c.value(.title, "")
        date = c.text(.date) ?? DateUtil.today()
        let s = c.text(.start)
        start = s ?? "09:00"
        end = c.text(.end) ?? DateUtil.fromMin(DateUtil.toMin(start) + 60)
        allDay = c.value(.allDay, false) || s == nil
        if let e = c.text(.endDate), e > date { endDate = e }
        if endDate != nil { allDay = true }
        color = c.text(.color) ?? eventColors[0]
        note = c.value(.note, "")
    }
}

struct Memo: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String = ""
    var body: String = ""
    var pinned: Bool = false
    var updated: Double = nowMillis()
    var drawing: Data? = nil   // PencilKit の手書きデータ
    var paper: String = "lined"   // blank 無地 / lined 罫線 / grid 方眼 / dots ドット
    var spacing: Double = 32      // 罫線の幅・方眼のマスの大きさ（pt）

    enum CodingKeys: String, CodingKey { case id, title, body, pinned, updated, drawing, paper, spacing }

    init(id: String = UUID().uuidString) {
        self.id = id
        let d = UserDefaults.standard
        paper = d.string(forKey: "defaultPaper") ?? "lined"
        let sp = d.double(forKey: "defaultSpacing")
        spacing = sp > 0 ? sp : 32
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.text(.id) ?? UUID().uuidString
        title = c.value(.title, "")
        body = c.value(.body, "")
        pinned = c.value(.pinned, false)
        updated = c.value(.updated, nowMillis())
        drawing = try? c.decodeIfPresent(Data.self, forKey: .drawing)
        paper = c.text(.paper) ?? "lined"
        spacing = c.value(.spacing, 32)
    }
}

struct AppData: Codable {
    var tasks: [TaskItem] = []
    var events: [EventItem] = []
    var memos: [Memo] = []
    var lists: [String] = ["仕事", "個人", "買い物"]

    enum CodingKeys: String, CodingKey { case tasks, events, memos, lists }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tasks = c.value(.tasks, [])
        events = c.value(.events, [])
        memos = c.value(.memos, [])
        lists = c.value(.lists, ["仕事", "個人", "買い物"])
    }
}

/// カレンダーに並べるための1件分
struct CalItem: Identifiable {
    var id: String          // "task:xxx" か "event:xxx"
    var title: String
    var start: String
    var end: String
    var color: Color
    var done: Bool
    var isTask: Bool
    var col: Int = 0
    var ncol: Int = 1

    var startMin: Int { DateUtil.toMin(start) }
    var endMin: Int { max(DateUtil.toMin(end), startMin + 15) }
}

// MARK: - 保存と操作

final class Store: ObservableObject {
    @Published var data = AppData() {
        didSet { scheduleSave() }
    }

    private var pending: DispatchWorkItem?
    private let fileURL: URL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("omnichi-data.json")

    init() {
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = decoded
        }
    }

    private func scheduleSave() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func saveNow() {
        pending?.cancel()
        pending = nil
        do {
            let raw = try JSONEncoder().encode(data)
            try raw.write(to: fileURL, options: .atomic)
        } catch {
            print("保存に失敗: \(error)")
        }
    }

    // バックアップ
    func exportURL() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("omnichi-book-backup-\(DateUtil.today()).json")
        if let raw = try? JSONEncoder().encode(data) { try? raw.write(to: url, options: .atomic) }
        return url
    }

    func importBackup(from url: URL) throws -> String {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let raw = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(AppData.self, from: raw)
        data = decoded
        saveNow()
        return "予定\(decoded.events.count)件・タスク\(decoded.tasks.count)件・メモ\(decoded.memos.count)件を読み込みました"
    }

    // タスク
    func task(_ id: String) -> TaskItem? { data.tasks.first { $0.id == id } }

    func upsert(_ t: TaskItem) {
        if let i = data.tasks.firstIndex(where: { $0.id == t.id }) { data.tasks[i] = t } else { data.tasks.append(t) }
    }

    func deleteTask(_ id: String) { data.tasks.removeAll { $0.id == id } }

    func toggleTask(_ id: String) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var t = data.tasks[i]
        t.done.toggle()
        t.doneAt = t.done ? DateUtil.today() : nil
        data.tasks[i] = t
        if t.done, let rule = t.repeatRule, let due = DateUtil.date(t.due) {
            var next = t
            next.id = UUID().uuidString
            next.done = false
            next.doneAt = nil
            next.created = nowMillis()
            switch rule {
            case "daily": next.due = DateUtil.ymd(DateUtil.addDays(due, 1))
            case "weekly": next.due = DateUtil.ymd(DateUtil.addDays(due, 7))
            case "monthly": next.due = DateUtil.ymd(DateUtil.addMonths(due, 1))
            default: next.due = DateUtil.ymd(DateUtil.cal.date(byAdding: .year, value: 1, to: due) ?? due)
            }
            data.tasks.append(next)
        }
    }

    // 予定
    func upsert(_ e: EventItem) {
        if let i = data.events.firstIndex(where: { $0.id == e.id }) { data.events[i] = e } else { data.events.append(e) }
    }

    func deleteEvent(_ id: String) { data.events.removeAll { $0.id == id } }

    // メモ
    func memoBinding(_ id: String) -> Binding<Memo> {
        Binding(
            get: { self.data.memos.first { $0.id == id } ?? Memo(id: id) },
            set: { newValue in
                guard let i = self.data.memos.firstIndex(where: { $0.id == id }) else { return }
                var m = newValue
                m.updated = nowMillis()
                self.data.memos[i] = m
            }
        )
    }

    func newMemo() -> String {
        let m = Memo()
        data.memos.append(m)
        return m.id
    }

    func deleteMemo(_ id: String) { data.memos.removeAll { $0.id == id } }

    // カテゴリ（リスト）
    func addList(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !data.lists.contains(n) else { return }
        data.lists.append(n)
    }

    func renameList(_ old: String, to new: String) {
        let n = new.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, n != old, !data.lists.contains(n),
              let i = data.lists.firstIndex(of: old) else { return }
        data.lists[i] = n
        for k in data.tasks.indices where data.tasks[k].list == old { data.tasks[k].list = n }
    }

    func deleteList(_ name: String) {
        data.lists.removeAll { $0 == name }
        for i in data.tasks.indices where data.tasks[i].list == name { data.tasks[i].list = "" }
    }

    // ドラッグ＆ドロップ（"task:xxx" / "event:xxx"）
    func drop(_ payload: String, date: String, minute: Int?) {
        let parts = payload.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        let snapped = minute.map { max(0, min(1425, ($0 - 15) / 15 * 15)) }
        if parts[0] == "task", let i = data.tasks.firstIndex(where: { $0.id == parts[1] }) {
            var t = data.tasks[i]
            t.due = date
            if let s = snapped {
                var dur = 60
                if let a = t.start, let b = t.end { dur = max(DateUtil.toMin(b) - DateUtil.toMin(a), 15) }
                t.start = DateUtil.fromMin(s)
                t.end = DateUtil.fromMin(min(s + dur, 1439))
            } else {
                t.start = nil
                t.end = nil
            }
            data.tasks[i] = t
        } else if parts[0] == "event", let i = data.events.firstIndex(where: { $0.id == parts[1] }) {
            var e = data.events[i]
            let span: Int = {
                guard let a = DateUtil.date(e.date), let b = DateUtil.date(e.endDate) else { return 0 }
                return DateUtil.cal.dateComponents([.day], from: a, to: b).day ?? 0
            }()
            e.date = date
            if span > 0, minute == nil, let d = DateUtil.date(date) {
                e.endDate = DateUtil.ymd(DateUtil.addDays(d, span))
            } else {
                e.endDate = nil
            }
            if let s = snapped {
                let dur = e.allDay ? 60 : max(DateUtil.toMin(e.end) - DateUtil.toMin(e.start), 15)
                e.allDay = false
                e.start = DateUtil.fromMin(s)
                e.end = DateUtil.fromMin(min(s + dur, 1439))
            } else {
                e.allDay = true
            }
            data.events[i] = e
        }
    }

    func moveTask(_ payload: String, toList list: String) {
        let parts = payload.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == "task",
              let i = data.tasks.firstIndex(where: { $0.id == parts[1] }) else { return }
        data.tasks[i].list = list
    }

    // カレンダー用
    func timedItems(on date: String) -> [CalItem] {
        var items: [CalItem] = data.events
            .filter { $0.date == date && !$0.allDay }
            .map { CalItem(id: "event:" + $0.id, title: $0.title, start: $0.start, end: $0.end,
                           color: Color(hex: $0.color), done: false, isTask: false) }
        items += data.tasks
            .filter { $0.due == date && $0.isScheduled }
            .map { CalItem(id: "task:" + $0.id, title: $0.title, start: $0.start ?? "09:00", end: $0.end ?? "10:00",
                           color: .green, done: $0.done, isTask: true) }
        return Store.layout(items)
    }

    func allDayItems(on date: String) -> [CalItem] {
        var items: [CalItem] = []
        for e in data.events where e.allDay && e.covers(date) {
            var title = e.title
            if let last = e.endDate, let ld = DateUtil.date(last) {
                title = e.date == date ? "\(e.title)（〜\(DateUtil.md(ld))）" : "⋯ \(e.title)"
            }
            items.append(CalItem(id: "event:" + e.id, title: title, start: "00:00", end: "00:00",
                                 color: Color(hex: e.color), done: false, isTask: false))
        }
        for t in data.tasks where t.due == date && !t.isScheduled {
            items.append(CalItem(id: "task:" + t.id, title: t.title, start: "00:00", end: "00:00",
                                 color: .green, done: t.done, isTask: true))
        }
        return items
    }

    /// 重なっている予定を横に並べる
    static func layout(_ input: [CalItem]) -> [CalItem] {
        let sorted = input.sorted { ($0.startMin, -$0.endMin) < ($1.startMin, -$1.endMin) }
        var result: [CalItem] = []
        var group: [CalItem] = []
        var groupEnd = -1

        func flush() {
            var colEnds: [Int] = []
            var g = group
            for i in g.indices {
                let s = g[i].startMin
                if let c = colEnds.firstIndex(where: { $0 <= s }) {
                    g[i].col = c
                    colEnds[c] = g[i].endMin
                } else {
                    g[i].col = colEnds.count
                    colEnds.append(g[i].endMin)
                }
            }
            for i in g.indices { g[i].ncol = colEnds.count }
            result += g
            group = []
        }

        for item in sorted {
            if item.startMin >= groupEnd && !group.isEmpty { flush() }
            group.append(item)
            groupEnd = max(groupEnd, item.endMin)
        }
        if !group.isEmpty { flush() }
        return result
    }
}

// MARK: - 画面の状態

enum PaneKind: String, CaseIterable, Identifiable {
    case calendar, tasks, memo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .calendar: return "カレンダー"
        case .tasks: return "タスク"
        case .memo: return "メモ"
        }
    }
}

enum CalMode: String { case day, week, month }

enum TaskFilter: String, CaseIterable, Identifiable {
    case all, today, unscheduled
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "すべて"
        case .today: return "今日まで"
        case .unscheduled: return "未予定"
        }
    }
}

enum SheetKind: Identifiable {
    case event(EventItem, Bool)   // 予定, 新規かどうか
    case task(TaskItem, Bool)
    case settings

    var id: String {
        switch self {
        case .event(let e, _): return "event-" + e.id
        case .task(let t, _): return "task-" + t.id
        case .settings: return "settings"
        }
    }
}

/// 左右それぞれの画面の状態（データは共通、表示は別々）
final class PaneState: ObservableObject {
    @Published var cursor = Date()
    @Published var calMode: CalMode = .week
    @Published var taskFilter: TaskFilter = .all
    @Published var showDone = false
    @Published var memoID: String? = nil
    @Published var memoOpen = false
    @Published var scrollTarget: Int? = nil
}

final class UIState: ObservableObject {
    @Published var left: PaneKind {
        didSet { UserDefaults.standard.set(left.rawValue, forKey: "paneLeft") }
    }
    @Published var right: PaneKind {
        didSet { UserDefaults.standard.set(right.rawValue, forKey: "paneRight") }
    }
    @Published var ratio: CGFloat {
        didSet { UserDefaults.standard.set(Double(ratio), forKey: "paneRatio") }
    }
    @Published var leftPane = PaneState()
    @Published var rightPane = PaneState()
    @Published var sheet: SheetKind? = nil
    @Published var flashID: String? = nil
    @Published var isNarrow = false

    init() {
        let d = UserDefaults.standard
        left = PaneKind(rawValue: d.string(forKey: "paneLeft") ?? "") ?? .calendar
        right = PaneKind(rawValue: d.string(forKey: "paneRight") ?? "") ?? .tasks
        let r = d.double(forKey: "paneRatio")
        ratio = r > 0.1 ? CGFloat(r) : 0.62
    }

    func swapPanes() {
        let l = left
        left = right
        right = l
        let lp = leftPane
        leftPane = rightPane
        rightPane = lp
        ratio = 1 - ratio
    }

    /// タスクの↗を押したとき：もう片方（またはカレンダー表示中の画面）でその日・その時間へ
    func jump(to t: TaskItem, from source: PaneState) {
        guard let d = DateUtil.date(t.due) else { return }
        let target: PaneState
        if isNarrow {
            left = .calendar
            target = leftPane
        } else if left == .calendar && leftPane !== source {
            target = leftPane
        } else if right == .calendar && rightPane !== source {
            target = rightPane
        } else if left == .calendar {
            target = leftPane
        } else if right == .calendar {
            target = rightPane
        } else if leftPane === source {
            right = .calendar
            target = rightPane
        } else {
            left = .calendar
            target = leftPane
        }
        target.cursor = d
        if target.calMode == .month { target.calMode = .week }
        if let s = t.start { target.scrollTarget = DateUtil.toMin(s) }
        flashID = "task:" + t.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.flashID == "task:" + t.id { self?.flashID = nil }
        }
    }
}

// MARK: - 日本の祝日

enum Holidays {
    private static var cache: [Int: [String: String]] = [:]

    static func name(_ d: Date) -> String? {
        let y = DateUtil.year(d)
        if cache[y] == nil { cache[y] = build(y) }
        return cache[y]?[DateUtil.ymd(d)]
    }

    static func isRedDay(_ d: Date) -> Bool { DateUtil.isSunday(d) || name(d) != nil }

    private static func build(_ y: Int) -> [String: String] {
        var base: [String: String] = [:]
        func key(_ m: Int, _ d: Int) -> String { String(format: "%04d-%02d-%02d", y, m, d) }
        func nthMonday(_ m: Int, _ n: Int) -> Int {
            guard let first = DateUtil.cal.date(from: DateComponents(year: y, month: m, day: 1)) else { return 1 }
            let wd = DateUtil.cal.component(.weekday, from: first) // 日=1
            return 1 + (9 - wd) % 7 + 7 * (n - 1)
        }
        let k = Double(y - 1980)
        let leap = Double((y - 1980) / 4)
        let shunbun = Int(floor(20.8431 + 0.242194 * k - leap))
        let shubun = Int(floor(23.2488 + 0.242194 * k - leap))

        base[key(1, 1)] = "元日"
        base[key(1, nthMonday(1, 2))] = "成人の日"
        base[key(2, 11)] = "建国記念の日"
        if y >= 2020 { base[key(2, 23)] = "天皇誕生日" }
        base[key(3, shunbun)] = "春分の日"
        base[key(4, 29)] = "昭和の日"
        base[key(5, 3)] = "憲法記念日"
        base[key(5, 4)] = "みどりの日"
        base[key(5, 5)] = "こどもの日"
        switch y {
        case 2020:
            base[key(7, 23)] = "海の日"; base[key(7, 24)] = "スポーツの日"; base[key(8, 10)] = "山の日"
        case 2021:
            base[key(7, 22)] = "海の日"; base[key(7, 23)] = "スポーツの日"; base[key(8, 8)] = "山の日"
        default:
            base[key(7, nthMonday(7, 3))] = "海の日"
            base[key(8, 11)] = "山の日"
            base[key(10, nthMonday(10, 2))] = y >= 2020 ? "スポーツの日" : "体育の日"
        }
        base[key(9, nthMonday(9, 3))] = "敬老の日"
        base[key(9, shubun)] = "秋分の日"
        base[key(11, 3)] = "文化の日"
        base[key(11, 23)] = "勤労感謝の日"

        // 振替休日・国民の休日
        var result = base
        guard let jan1 = DateUtil.cal.date(from: DateComponents(year: y, month: 1, day: 1)) else { return result }
        for i in 0..<366 {
            let d = DateUtil.addDays(jan1, i)
            if DateUtil.year(d) != y { break }
            let dk = DateUtil.ymd(d)
            if base[dk] != nil { continue }
            var p = DateUtil.addDays(d, -1)
            var substitute = false
            while base[DateUtil.ymd(p)] != nil {
                if DateUtil.isSunday(p) { substitute = true; break }
                p = DateUtil.addDays(p, -1)
            }
            if substitute && !DateUtil.isSunday(d) {
                result[dk] = "振替休日"
            } else if !DateUtil.isSunday(d),
                      base[DateUtil.ymd(DateUtil.addDays(d, -1))] != nil,
                      base[DateUtil.ymd(DateUtil.addDays(d, 1))] != nil {
                result[dk] = "国民の休日"
            }
        }
        return result
    }
}
