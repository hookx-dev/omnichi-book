import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @Environment(\.scenePhase) private var scenePhase
    @State private var dragStartRatio: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
            let narrow = geo.size.width < 700
            Group {
                if narrow {
                    PaneContainer(kind: $ui.left)
                        .environmentObject(ui.leftPane)
                        .id(ObjectIdentifier(ui.leftPane))
                } else {
                    HStack(spacing: 0) {
                        PaneContainer(kind: $ui.left)
                            .environmentObject(ui.leftPane)
                            .id(ObjectIdentifier(ui.leftPane))
                            .frame(width: max(220, (geo.size.width - 22) * ui.ratio))
                        divider(totalWidth: geo.size.width, originX: geo.frame(in: .global).minX)
                        PaneContainer(kind: $ui.right)
                            .environmentObject(ui.rightPane)
                            .id(ObjectIdentifier(ui.rightPane))
                    }
                }
            }
            .onAppear { ui.isNarrow = narrow }
            .onChange(of: narrow) { _, newValue in ui.isNarrow = newValue }
        }
        // キーボードが出ても画面全体を組み直さない（組み直しでキーボードが消えるのを防ぐ）
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Color(.systemGroupedBackground))
        .environment(\.locale, Locale(identifier: "ja_JP"))
        .sheet(item: $ui.sheet) { sheet in
            Group {
                switch sheet {
                case .event(let e, let isNew): EventEditor(ev: e, isNew: isNew)
                case .task(let t, let isNew): TaskEditor(task: t, isNew: isNew)
                case .settings: SettingsView()
                }
            }
            .environmentObject(store)
            .environmentObject(ui)
            .environment(\.locale, Locale(identifier: "ja_JP"))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.saveNow() }
        }
    }

    /// 左右の境目（タップで入れ替え・左右にスライドで幅を変える）
    private func divider(totalWidth: CGFloat, originX: CGFloat) -> some View {
        ZStack {
            Color(.systemGroupedBackground)
            VStack(spacing: 8) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                Capsule().fill(Color.gray.opacity(dragStartRatio == nil ? 0.35 : 0.7))
                    .frame(width: 5, height: 56)
            }
        }
        .frame(width: 22)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) { ui.swapPanes() }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    if dragStartRatio == nil { dragStartRatio = ui.ratio }
                    let base = dragStartRatio ?? ui.ratio
                    let r = base + v.translation.width / max(totalWidth - 22, 1)
                    ui.ratio = min(0.8, max(0.22, r))
                }
                .onEnded { _ in dragStartRatio = nil }
        )
    }
}

struct PaneContainer: View {
    @Binding var kind: PaneKind

    var body: some View {
        Group {
            switch kind {
            case .calendar: CalendarPane(kind: $kind)
            case .tasks: TasksPane(kind: $kind)
            case .memo: MemoPane(kind: $kind)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}

/// 各画面の一番上（カレンダー/タスク/メモの切り替え＋右側のボタン）
struct PaneHeader<Trailing: View>: View {
    @Binding var kind: PaneKind
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            Picker("表示", selection: $kind) {
                ForEach(PaneKind.allCases) { k in
                    Text(k.label).tag(k)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 250)
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }
}

/// 丸いアイコンボタン
struct CircleIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .medium))
            .frame(width: 34, height: 34)
            .background(Circle().fill(Color(.tertiarySystemFill)))
    }
}

/// 「TASKS / タスク」のような見出し
struct PaneTitle: View {
    let small: String
    let big: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(small).font(.system(size: 10)).kerning(2).foregroundStyle(Color.secondary)
                Text(big).font(.system(size: 26, weight: .light))
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 6)
    }
}
