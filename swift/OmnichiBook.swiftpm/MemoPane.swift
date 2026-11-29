import SwiftUI
import PencilKit

struct MemoPane: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    @Binding var kind: PaneKind

    private var openID: String? {
        guard pane.memoOpen, let id = pane.memoID, store.data.memos.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(kind: $kind) {
                HStack(spacing: 6) {
                    if openID != nil {
                        Button { pane.memoOpen = false } label: { CircleIcon(systemName: "list.bullet") }
                    }
                    Button {
                        pane.memoID = store.newMemo()
                        pane.memoOpen = true
                    } label: { CircleIcon(systemName: "square.and.pencil") }
                }
                .buttonStyle(.plain)
            }
            if let id = openID {
                MemoEditor(memoID: id)
                    .id(id)
            } else {
                MemoList()
            }
        }
    }
}

/// たまっていくメモの一覧
struct MemoList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    @State private var query = ""

    private var memos: [Memo] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.data.memos
            .filter { q.isEmpty || ($0.title + " " + $0.body).lowercased().contains(q) }
            .sorted { ($0.pinned ? 1 : 0, $0.updated) > ($1.pinned ? 1 : 0, $1.updated) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneTitle(small: "MEMO", big: "メモ")
            TextField("メモを検索", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            List {
                ForEach(memos) { m in
                    Button {
                        pane.memoID = m.id
                        pane.memoOpen = true
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text((m.pinned ? "📌 " : "") + (m.title.isEmpty ? "無題のメモ" : m.title))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.primary)
                            Text(subtitle(m))
                                .font(.system(size: 12))
                                .foregroundStyle(Color.secondary)
                                .lineLimit(2)
                        }
                        .padding(.vertical, 3)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { store.deleteMemo(m.id) } label: { Label("削除", systemImage: "trash") }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            let b = store.memoBinding(m.id)
                            b.wrappedValue.pinned.toggle()
                        } label: { Label(m.pinned ? "ピン解除" : "ピン留め", systemImage: "pin") }
                        .tint(.orange)
                    }
                }
            }
            .listStyle(.plain)
            .overlay {
                if memos.isEmpty {
                    VStack(spacing: 12) {
                        Text(query.isEmpty ? "メモはまだありません" : "見つかりません").foregroundStyle(Color.secondary)
                        if query.isEmpty {
                            Button("新しいメモを作る") {
                                pane.memoID = store.newMemo()
                                pane.memoOpen = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            Text("\(store.data.memos.count)件のメモ　左右にスワイプでピン留め・削除")
                .font(.system(size: 11))
                .foregroundStyle(Color.secondary)
                .padding(.vertical, 8)
        }
    }

    private func subtitle(_ m: Memo) -> String {
        let date = Date(timeIntervalSince1970: m.updated / 1000)
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d HH:mm"
        let text = m.body.replacingOccurrences(of: "\n", with: " ")
        return f.string(from: date) + "  " + (text.isEmpty ? (m.drawing == nil ? "" : "✍️ 手書き") : text)
    }
}

struct MemoEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var pane: PaneState
    let memoID: String
    @State private var confirmDelete = false
    @State private var showText = false
    @State private var showTools = false
    @AppStorage("fingerDraw") private var fingerDraw = false

    private let spacings: [Double] = [16, 20, 24, 28, 32, 40, 48, 60, 80]

    var body: some View {
        let memo = store.memoBinding(memoID)
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                TextField("タイトル", text: memo.title)
                    .font(.system(size: 22, weight: .light))
                AssistButtons(text: memo.title)

                // ペン（ツールパレットを出す）
                Button { showTools.toggle() } label: { Image(systemName: showTools ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle") }
                    .help("ペンのツールを表示／しまう")
                // 指でも描く
                Button { fingerDraw.toggle() } label: {
                    Image(systemName: fingerDraw ? "hand.draw.fill" : "hand.draw")
                }
                .help(fingerDraw ? "指でも描く（オン）" : "指でも描く（オフ）")
                // 用紙
                Menu {
                    Picker("用紙", selection: memo.paper) {
                        Label("無地", systemImage: "square").tag("blank")
                        Label("罫線", systemImage: "line.3.horizontal").tag("lined")
                        Label("方眼", systemImage: "squareshape.split.3x3").tag("grid")
                        Label("ドット", systemImage: "circle.grid.3x3").tag("dots")
                    }
                    .pickerStyle(.menu)
                    Picker("罫線の幅・マスの大きさ", selection: memo.spacing) {
                        ForEach(spacings, id: \.self) { v in
                            Text("\(Int(v)) pt").tag(v)
                        }
                    }
                    .pickerStyle(.menu)
                    Button {
                        UserDefaults.standard.set(memo.wrappedValue.paper, forKey: "defaultPaper")
                        UserDefaults.standard.set(memo.wrappedValue.spacing, forKey: "defaultSpacing")
                    } label: { Label("この用紙を新しいメモの標準にする", systemImage: "star") }
                } label: {
                    Image(systemName: "doc.plaintext")
                }
                // テキスト欄
                Button { withAnimation { showText.toggle() } } label: {
                    Image(systemName: showText ? "text.alignleft" : "character.cursor.ibeam")
                }
                .help("テキスト欄の表示")
                Button {
                    memo.wrappedValue.pinned.toggle()
                } label: {
                    Image(systemName: memo.wrappedValue.pinned ? "pin.fill" : "pin")
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 17))
            .padding(.horizontal, 18)
            .padding(.bottom, 6)

            if showText {
                ZStack(alignment: .topLeading) {
                    if memo.wrappedValue.body.isEmpty {
                        Text("テキストでメモ…（ペンシルで書けば文字になります）")
                            .foregroundStyle(Color.secondary.opacity(0.7))
                            .padding(.horizontal, 18)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: memo.body)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 13)
                        .padding(.trailing, 80)
                    HStack {
                        Spacer()
                        AssistButtons(text: memo.body)
                            .padding(.trailing, 12)
                            .padding(.top, 4)
                    }
                }
                .frame(height: 120)
                Divider()
            }

            PencilCanvas(drawing: memo.drawing,
                         memoID: memoID,
                         paper: memo.wrappedValue.paper,
                         spacing: CGFloat(memo.wrappedValue.spacing),
                         fingerDraw: fingerDraw,
                         showTools: showTools)
        }
        .onAppear { showText = !memo.wrappedValue.body.isEmpty }
        .confirmationDialog("このメモを削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                store.deleteMemo(memoID)
                pane.memoID = nil
                pane.memoOpen = false
            }
        }
    }
}

/// Apple純正の手書き（PencilKit）。用紙（無地・罫線・方眼・ドット）つき
struct PencilCanvas: UIViewRepresentable {
    @Binding var drawing: Data?
    let memoID: String
    let paper: String
    let spacing: CGFloat
    let fingerDraw: Bool
    let showTools: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.overrideUserInterfaceStyle = .light   // 紙は白で統一
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.alwaysBounceVertical = true
        canvas.drawingPolicy = fingerDraw ? .anyInput : .pencilOnly
        canvas.delegate = context.coordinator
        canvas.tool = PKInkingTool(.pen, color: .black, width: 3)

        let paperView = UIView()
        paperView.isUserInteractionEnabled = false
        canvas.insertSubview(paperView, at: 0)
        context.coordinator.paperView = paperView
        context.coordinator.applyPaper(paper, spacing)

        context.coordinator.load(into: canvas, data: drawing, id: memoID)

        // ツールパレットはペンボタンを押したときだけ出す
        // （常に出していると、文字入力でキーボードが出なくなるため）
        // PKToolPicker はペンボタンを押したときに初めて作る
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        let co = context.coordinator
        co.parent = self
        if co.loadedID != memoID { co.load(into: canvas, data: drawing, id: memoID) }
        let policy: PKCanvasViewDrawingPolicy = fingerDraw ? .anyInput : .pencilOnly
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        co.applyPaper(paper, spacing)
        if co.toolsShown != showTools {
            co.toolsShown = showTools
            if showTools {
                let picker = co.picker ?? PKToolPicker()
                if co.picker == nil {
                    picker.addObserver(canvas)
                    co.picker = picker
                }
                picker.setVisible(true, forFirstResponder: canvas)
                canvas.becomeFirstResponder()
            } else if let picker = co.picker {
                picker.setVisible(false, forFirstResponder: canvas)
                picker.removeObserver(canvas)
                co.picker = nil
                canvas.resignFirstResponder()
            }
        }
        co.fitContent(canvas)
    }

    static func dismantleUIView(_ canvas: PKCanvasView, coordinator: Coordinator) {
        coordinator.picker?.setVisible(false, forFirstResponder: canvas)
        coordinator.picker?.removeObserver(canvas)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilCanvas
        var picker: PKToolPicker?
        var paperView: UIView?
        var loadedID: String?
        var toolsShown = false
        private var paperKey = ""
        private var isLoading = false

        init(_ parent: PencilCanvas) { self.parent = parent }

        func load(into canvas: PKCanvasView, data: Data?, id: String) {
            isLoading = true
            if let data = data, let d = try? PKDrawing(data: data) {
                canvas.drawing = d
            } else {
                canvas.drawing = PKDrawing()
            }
            loadedID = id
            isLoading = false
            fitContent(canvas)
        }

        /// 用紙の模様（小さな画像をタイル状に並べるので軽い）
        func applyPaper(_ style: String, _ spacing: CGFloat) {
            let key = "\(style)-\(spacing)"
            guard key != paperKey, let view = paperView else { return }
            paperKey = key
            let s = max(8, spacing)
            let lineColor = UIColor(white: 0.78, alpha: 1)
            if style == "blank" {
                view.backgroundColor = .white
                return
            }
            let size = CGSize(width: s, height: s)
            let image = UIGraphicsImageRenderer(size: size).image { ctx in
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                lineColor.setStroke()
                lineColor.setFill()
                let path = UIBezierPath()
                path.lineWidth = 0.7
                switch style {
                case "grid":
                    path.move(to: CGPoint(x: 0, y: s - 0.35)); path.addLine(to: CGPoint(x: s, y: s - 0.35))
                    path.move(to: CGPoint(x: s - 0.35, y: 0)); path.addLine(to: CGPoint(x: s - 0.35, y: s))
                    path.stroke()
                case "dots":
                    UIBezierPath(ovalIn: CGRect(x: s / 2 - 1.2, y: s / 2 - 1.2, width: 2.4, height: 2.4)).fill()
                default: // lined
                    path.move(to: CGPoint(x: 0, y: s - 0.35)); path.addLine(to: CGPoint(x: s, y: s - 0.35))
                    path.stroke()
                }
            }
            view.backgroundColor = UIColor(patternImage: image)
        }

        /// 下に書き足せるよう、書いた分より大きくスクロールできるようにする
        func fitContent(_ canvas: PKCanvasView) {
            let w = canvas.bounds.width
            guard w > 0 else { return }
            let h = max(canvas.bounds.height * 1.5, canvas.drawing.bounds.maxY + 600)
            if abs(canvas.contentSize.height - h) > 1 || abs(canvas.contentSize.width - w) > 1 {
                canvas.contentSize = CGSize(width: w, height: h)
            }
            if let p = paperView {
                p.frame = CGRect(x: 0, y: 0, width: w, height: max(h, canvas.bounds.height))
                canvas.sendSubviewToBack(p)
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isLoading else { return }
            parent.drawing = canvasView.drawing.dataRepresentation()
            fitContent(canvasView)
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            // パレット表示中だけキャンバスを入力の主役にする（キーボードを奪わない）
            if toolsShown && !canvasView.isFirstResponder { canvasView.becomeFirstResponder() }
        }
    }
}
