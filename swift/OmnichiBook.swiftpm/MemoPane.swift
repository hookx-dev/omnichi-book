import SwiftUI
import PencilKit

struct MemoPane: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @Binding var kind: PaneKind
    @State private var showList = false

    private var currentID: String? {
        if let id = ui.memoID, store.data.memos.contains(where: { $0.id == id }) { return id }
        return store.data.memos.max(by: { $0.updated < $1.updated })?.id
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(kind: $kind) {
                HStack(spacing: 6) {
                    Button { showList = true } label: { CircleIcon(systemName: "list.bullet") }
                    Button { ui.memoID = store.newMemo() } label: { CircleIcon(systemName: "square.and.pencil") }
                }
                .buttonStyle(.plain)
            }
            if let id = currentID {
                MemoEditor(memoID: id)
                    .id(id)
            } else {
                Spacer()
                VStack(spacing: 12) {
                    Text("メモはまだありません").foregroundStyle(Color.secondary)
                    Button("新しいメモを作る") { ui.memoID = store.newMemo() }
                        .buttonStyle(.borderedProminent)
                }
                Spacer()
            }
        }
        .sheet(isPresented: $showList) {
            MemoListView(selected: currentID) { id in
                ui.memoID = id
                showList = false
            }
            .environmentObject(store)
        }
    }
}

struct MemoEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let memoID: String
    @State private var confirmDelete = false

    var body: some View {
        let memo = store.memoBinding(memoID)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("タイトル", text: memo.title)
                    .font(.system(size: 22, weight: .light))
                Button {
                    memo.wrappedValue.pinned.toggle()
                } label: {
                    Image(systemName: memo.wrappedValue.pinned ? "pin.fill" : "pin")
                }
                .buttonStyle(.borderless)
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 4)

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
            }
            .frame(height: 110)

            Divider().padding(.horizontal, 14)

            PencilCanvas(drawing: memo.drawing, memoID: memoID)
        }
        .confirmationDialog("このメモを削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                store.deleteMemo(memoID)
                ui.memoID = nil
            }
        }
    }
}

/// Apple純正の手書き（PencilKit）。ツールパレットもそのまま使えます
struct PencilCanvas: UIViewRepresentable {
    @Binding var drawing: Data?
    let memoID: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .default   // ペンシルで描く・指でスクロール（パレットで変更可）
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.alwaysBounceVertical = true
        canvas.delegate = context.coordinator
        canvas.tool = PKInkingTool(.pen, color: .label, width: 3)
        context.coordinator.load(into: canvas, data: drawing, id: memoID)

        let picker = PKToolPicker()
        picker.setVisible(true, forFirstResponder: canvas)
        picker.addObserver(canvas)
        context.coordinator.picker = picker
        DispatchQueue.main.async { canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedID != memoID {
            context.coordinator.load(into: canvas, data: drawing, id: memoID)
        }
        context.coordinator.fitContent(canvas)
    }

    static func dismantleUIView(_ canvas: PKCanvasView, coordinator: Coordinator) {
        coordinator.picker?.setVisible(false, forFirstResponder: canvas)
        coordinator.picker?.removeObserver(canvas)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilCanvas
        var picker: PKToolPicker?
        var loadedID: String?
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

        /// 下に書き足せるよう、書いた分より少し大きくスクロールできるようにする
        func fitContent(_ canvas: PKCanvasView) {
            let w = canvas.bounds.width
            guard w > 0 else { return }
            let h = max(canvas.bounds.height * 1.5, canvas.drawing.bounds.maxY + 500)
            if abs(canvas.contentSize.height - h) > 1 || abs(canvas.contentSize.width - w) > 1 {
                canvas.contentSize = CGSize(width: w, height: h)
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isLoading else { return }
            parent.drawing = canvasView.drawing.dataRepresentation()
            fitContent(canvasView)
        }
    }
}

struct MemoListView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let selected: String?
    let onSelect: (String) -> Void
    @State private var query = ""

    private var memos: [Memo] {
        let q = query.lowercased()
        return store.data.memos
            .filter { q.isEmpty || ($0.title + " " + $0.body).lowercased().contains(q) }
            .sorted { ($0.pinned ? 1 : 0, $0.updated) > ($1.pinned ? 1 : 0, $1.updated) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(memos) { m in
                    Button {
                        onSelect(m.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text((m.pinned ? "📌 " : "") + (m.title.isEmpty ? "無題のメモ" : m.title))
                                .font(.headline)
                                .foregroundStyle(Color.primary)
                            Text(subtitle(m))
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }
                    .listRowBackground(m.id == selected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemGroupedBackground))
                }
                .onDelete { idx in
                    for i in idx { store.deleteMemo(memos[i].id) }
                }
            }
            .overlay {
                if memos.isEmpty {
                    Text(query.isEmpty ? "メモはまだありません" : "見つかりません").foregroundStyle(Color.secondary)
                }
            }
            .searchable(text: $query, prompt: "メモを検索")
            .navigationTitle("メモ一覧")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSelect(store.newMemo())
                    } label: { Image(systemName: "square.and.pencil") }
                }
            }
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
