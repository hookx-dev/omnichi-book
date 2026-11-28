import SwiftUI

let hourHeight: CGFloat = 52
let gutterWidth: CGFloat = 46

struct CalendarPane: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    @Binding var kind: PaneKind

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(kind: $kind) {
                HStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 30, height: 30) }
                        Button("今日") { pane.cursor = Date() }.font(.system(size: 13)).frame(height: 30).padding(.horizontal, 4)
                        Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 30, height: 30) }
                    }
                    .buttonStyle(.plain)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))

                    Picker("", selection: $pane.calMode) {
                        Text("日").tag(CalMode.day)
                        Text("週").tag(CalMode.week)
                        Text("月").tag(CalMode.month)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 112)

                    Button {
                        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
                        let m = ((now.hour ?? 9) * 60 + (now.minute ?? 0) + 29) / 30 * 30
                        let sameDay = DateUtil.ymd(pane.cursor) == DateUtil.today()
                        let sameWeek = DateUtil.weekStart(pane.cursor) == DateUtil.weekStart(Date())
                        let date = (pane.calMode == .week && sameWeek) || sameDay ? Date() : pane.cursor
                        ui.sheet = .event(EventItem(date: DateUtil.ymd(date), start: DateUtil.fromMin(m)), true)
                    } label: { CircleIcon(systemName: "plus") }
                    .buttonStyle(.plain)
                }
            }

            titleRow

            switch pane.calMode {
            case .day:
                TimeGrid(days: [Calendar.current.startOfDay(for: pane.cursor)])
            case .week:
                let ws = DateUtil.weekStart(pane.cursor)
                TimeGrid(days: (0..<7).map { DateUtil.addDays(ws, $0) })
            case .month:
                MonthScrollView()
            }
        }
    }

    private func move(_ n: Int) {
        withAnimation {
            switch pane.calMode {
            case .day: pane.cursor = DateUtil.addDays(pane.cursor, n)
            case .week: pane.cursor = DateUtil.addDays(pane.cursor, 7 * n)
            case .month: pane.cursor = DateUtil.addMonths(DateUtil.firstOfMonth(pane.cursor), n)
            }
        }
    }

    private var titleRow: some View {
        let base = pane.calMode == .week ? DateUtil.weekStart(pane.cursor) : pane.cursor
        let subtitle: String
        switch pane.calMode {
        case .day:
            subtitle = "\(DateUtil.md(pane.cursor))(\(DateUtil.dow(pane.cursor)))" + (Holidays.name(pane.cursor).map { "  \($0)" } ?? "")
        case .week:
            let ws = DateUtil.weekStart(pane.cursor)
            subtitle = "\(DateUtil.md(ws)) — \(DateUtil.md(DateUtil.addDays(ws, 6)))"
        case .month:
            subtitle = ""
        }
        return HStack(alignment: .bottom, spacing: 10) {
            Text("\(DateUtil.month(base))")
                .font(.system(size: 44, weight: .ultraLight))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(DateUtil.monthNames[DateUtil.month(base) - 1]) \(String(DateUtil.year(base)))")
                    .font(.system(size: 11, weight: .semibold)).kerning(0.5)
                    .foregroundStyle(Color.red)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Color.secondary)
                }
            }
            .padding(.bottom, 6)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 4)
    }
}

// MARK: - 日・週の時間割

struct TimeGrid: View {
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    let days: [Date]

    var body: some View {
        let todayKey = DateUtil.today()
        VStack(spacing: 0) {
            // 曜日・日付・祝日
            HStack(spacing: 0) {
                Color.clear.frame(width: gutterWidth, height: 1)
                ForEach(days, id: \.self) { d in
                    DayHeader(date: d, isToday: DateUtil.ymd(d) == todayKey)
                        .frame(maxWidth: .infinity)
                }
            }
            Divider()

            // 終日の行
            HStack(alignment: .top, spacing: 0) {
                Text("終日").font(.system(size: 10)).foregroundStyle(Color.secondary)
                    .frame(width: gutterWidth, alignment: .trailing).padding(.top, 6)
                ForEach(days, id: \.self) { d in
                    AllDayCell(date: DateUtil.ymd(d))
                }
            }
            Divider()

            // 時間割
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(h == 0 ? "" : "\(h):00")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color.secondary)
                                    .offset(y: -6)
                                    .padding(.trailing, 6)
                                    .frame(width: gutterWidth, height: hourHeight, alignment: .topTrailing)
                                    .id("h\(h)")
                            }
                        }
                        ForEach(days, id: \.self) { d in
                            DayColumn(date: DateUtil.ymd(d))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: hourHeight * 24)
                }
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo("h7", anchor: .top) }
                }
                .onChange(of: pane.scrollTarget) { _, target in
                    guard let m = target else { return }
                    withAnimation { proxy.scrollTo("h\(max(0, m / 60 - 1))", anchor: .top) }
                    pane.scrollTarget = nil
                }
            }
        }
    }
}

struct DayHeader: View {
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    let date: Date
    let isToday: Bool

    var body: some View {
        let holiday = Holidays.name(date)
        let red = DateUtil.isSunday(date) || holiday != nil
        VStack(spacing: 1) {
            Text(DateUtil.dow(date)).font(.system(size: 11))
                .foregroundStyle(red ? Color.red : (DateUtil.cal.component(.weekday, from: date) == 7 ? Color.blue : Color.secondary))
            Text("\(DateUtil.day(date))")
                .font(.system(size: 19, weight: isToday ? .medium : .light))
                .foregroundStyle(isToday ? Color.white : (red ? Color.red : Color.primary))
                .frame(width: 34, height: 34)
                .background(Circle().fill(isToday ? Color.red : Color.clear))
            Text(holiday ?? " ")
                .font(.system(size: 9))
                .foregroundStyle(Color.red)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.bottom, 3)
        .contentShape(Rectangle())
        .onTapGesture {
            pane.cursor = date
            pane.calMode = .day
        }
    }
}

/// 終日の予定・時間の決まっていないタスク
struct AllDayCell: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let date: String
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(store.allDayItems(on: date)) { item in
                Chip(item: item)
                    .onTapGesture { openItem(item.id, store: store, ui: ui) }
                    .draggable(item.id) { Chip(item: item).frame(width: 120) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 26, alignment: .topLeading)
        .padding(2)
        .background(targeted ? Color.green.opacity(0.15) : Color.clear)
        .overlay(alignment: .leading) { Rectangle().fill(Color.gray.opacity(0.4)).frame(width: 0.5) }
        .contentShape(Rectangle())
        .onTapGesture {
            ui.sheet = .event(EventItem(date: date, allDay: true), true)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let first = items.first else { return false }
            store.drop(first, date: date, minute: nil)
            return true
        } isTargeted: { targeted = $0 }
    }
}

struct Chip: View {
    let item: CalItem
    var body: some View {
        Text((item.isTask ? "☐ " : "") + item.title)
            .font(.system(size: 11))
            .lineLimit(1)
            .strikethrough(item.done)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(item.color)
            .background(RoundedRectangle(cornerRadius: 5).fill(item.color.opacity(0.15)))
            .opacity(item.done ? 0.5 : 1)
    }
}

/// 1日分の時間割の列
struct DayColumn: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let date: String
    @State private var targeted = false

    var body: some View {
        let items = store.timedItems(on: date)
        let isToday = date == DateUtil.today()
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // 罫線
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { _ in
                        Rectangle().fill(Color.clear)
                            .frame(height: hourHeight)
                            .overlay(alignment: .top) { Rectangle().fill(Color.gray.opacity(0.45)).frame(height: 0.8) }
                            .overlay { Rectangle().fill(Color.gray.opacity(0.15)).frame(height: 0.5) }
                    }
                }
                .background(isToday ? Color.red.opacity(0.03) : (targeted ? Color.green.opacity(0.08) : Color.clear))
                Rectangle().fill(Color.gray.opacity(0.45)).frame(width: 0.8, height: hourHeight * 24)

                // 予定とタスク
                ForEach(items) { item in
                    let w = geo.size.width / CGFloat(item.ncol)
                    let h = max(CGFloat(item.endMin - item.startMin) / 60 * hourHeight, 18) - 2
                    BlockView(item: item, flashing: ui.flashID == item.id)
                        .frame(width: max(w - 4, 10), height: h)
                        .contentShape(Rectangle())
                        .onTapGesture { openItem(item.id, store: store, ui: ui) }
                        .draggable(item.id) {
                            BlockView(item: item, flashing: false).frame(width: 130, height: 44)
                        }
                        .offset(x: CGFloat(item.col) * w + 2, y: CGFloat(item.startMin) / 60 * hourHeight)
                }

                // 現在時刻の線
                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: context.date)
                        let m = CGFloat((c.hour ?? 0) * 60 + (c.minute ?? 0))
                        Rectangle().fill(Color.red)
                            .frame(width: geo.size.width, height: 2)
                            .offset(y: m / 60 * hourHeight)
                            .allowsHitTesting(false)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                let m = Int(location.y / hourHeight * 60) / 30 * 30
                ui.sheet = .event(EventItem(date: date, start: DateUtil.fromMin(m)), true)
            }
            .dropDestination(for: String.self) { items, location in
                guard let first = items.first else { return false }
                store.drop(first, date: date, minute: Int(location.y / hourHeight * 60))
                return true
            } isTargeted: { targeted = $0 }
        }
        .frame(height: hourHeight * 24)
    }
}

struct BlockView: View {
    let item: CalItem
    let flashing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text((item.isTask && item.done ? "【完了】" : "") + item.title)
                .font(.system(size: 11, weight: .semibold))
                .strikethrough(item.done)
                .lineLimit(3)
            if item.endMin - item.startMin >= 45 {
                Text("\(item.start) – \(item.end)")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.leading, 7)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(item.color.opacity(0.16))
        .overlay(alignment: .leading) { Rectangle().fill(item.color).frame(width: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: flashing ? 3 : 0))
        .opacity(item.done ? 0.55 : 1)
    }
}

/// "task:xxx" / "event:xxx" を開く
func openItem(_ ref: String, store: Store, ui: UIState) {
    let parts = ref.split(separator: ":", maxSplits: 1).map(String.init)
    guard parts.count == 2 else { return }
    if parts[0] == "task", let t = store.task(parts[1]) {
        ui.sheet = .task(t, false)
    } else if parts[0] == "event", let e = store.data.events.first(where: { $0.id == parts[1] }) {
        ui.sheet = .event(e, false)
    }
}

// MARK: - 月表示（上下にスクロールすると月が変わる）

struct MonthScrollView: View {
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    @State private var months: [Date] = []
    @State private var position: Date? = nil

    private func build(around d: Date) {
        let f = DateUtil.firstOfMonth(d)
        months = (-24...24).map { DateUtil.addMonths(f, $0) }
    }

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                ForEach(Array(DateUtil.dowNames.enumerated()), id: \.offset) { i, d in
                    Text(d).font(.system(size: 11))
                        .foregroundStyle(i == 0 ? Color.red : (i == 6 ? Color.blue : Color.primary))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
            Divider()
            ScrollView(.vertical) {
                LazyVStack(spacing: 14) {
                    ForEach(months, id: \.self) { m in
                        MonthBlock(month: m)
                            .id(m)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .scrollPosition(id: $position, anchor: .top)
        }
        .onAppear {
            build(around: pane.cursor)
            position = DateUtil.firstOfMonth(pane.cursor)
        }
        .onChange(of: position) { _, p in
            guard let p = p else { return }
            if DateUtil.firstOfMonth(pane.cursor) != p { pane.cursor = p }
        }
        .onChange(of: pane.cursor) { _, c in
            let target = DateUtil.firstOfMonth(c)
            guard position != target else { return }
            if !months.contains(target) { build(around: target) }
            withAnimation { position = target }
        }
    }
}

struct MonthBlock: View {
    let month: Date
    private let cellHeight: CGFloat = 92

    private var cells: [Date?] {
        let first = DateUtil.firstOfMonth(month)
        let lead = DateUtil.cal.component(.weekday, from: first) - 1
        let count = DateUtil.cal.range(of: .day, in: .month, for: first)?.count ?? 30
        var arr: [Date?] = Array(repeating: nil, count: lead)
        arr += (0..<count).map { Optional(DateUtil.addDays(first, $0)) }
        while arr.count % 7 != 0 { arr.append(nil) }
        return arr
    }

    var body: some View {
        let todayKey = DateUtil.today()
        let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
        VStack(alignment: .leading, spacing: 6) {
            Text("\(String(DateUtil.year(month)))年\(DateUtil.month(month))月")
                .font(.system(size: 17, weight: .semibold))
                .padding(.leading, 4)
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d = d {
                        MonthCell(date: d, isToday: DateUtil.ymd(d) == todayKey)
                            .frame(height: cellHeight)
                    } else {
                        Color.clear.frame(height: cellHeight)
                    }
                }
            }
        }
    }
}

struct MonthCell: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    let date: Date
    let isToday: Bool
    @State private var targeted = false

    var body: some View {
        let key = DateUtil.ymd(date)
        let holiday = Holidays.name(date)
        let red = DateUtil.isSunday(date) || holiday != nil
        let items = store.allDayItems(on: key) + store.timedItems(on: key).sorted { $0.startMin < $1.startMin }
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text("\(DateUtil.day(date))")
                    .font(.system(size: 14, weight: isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Color.white : (red ? Color.red : Color.primary))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(isToday ? Color.red : Color.clear))
                    .onTapGesture {
                        pane.cursor = date
                        pane.calMode = .day
                    }
                if let h = holiday {
                    Text(h).font(.system(size: 9)).foregroundStyle(Color.red).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            ForEach(items.prefix(3)) { item in
                Chip(item: item)
                    .onTapGesture { openItem(item.id, store: store, ui: ui) }
                    .draggable(item.id) { Chip(item: item).frame(width: 120) }
            }
            if items.count > 3 {
                Text("他\(items.count - 3)件").font(.system(size: 10)).foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8).fill(targeted ? Color.green.opacity(0.15) : Color(.systemBackground)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(isToday ? Color.red.opacity(0.6) : Color.gray.opacity(0.35), lineWidth: isToday ? 1.5 : 0.8))
        .contentShape(Rectangle())
        .onTapGesture {
            ui.sheet = .event(EventItem(date: key, allDay: false), true)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let first = items.first else { return false }
            store.drop(first, date: key, minute: nil)
            return true
        } isTargeted: { targeted = $0 }
    }
}
