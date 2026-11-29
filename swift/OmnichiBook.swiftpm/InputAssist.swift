import SwiftUI
import Speech
import AVFoundation

/// キーボードが出ない環境向けの入力補助（音声入力・貼り付け）
/// iPadOS 27 + Swift Playgrounds ではソフトウェアキーボードが出ない不具合があるため
final class Dictation: ObservableObject {
    static let shared = Dictation()

    @Published var activeID: UUID? = nil
    @Published var errorID: UUID? = nil
    @Published var errorText = ""

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    /// 押すたびに 録音開始 ⇄ 停止
    func toggle(id: UUID, base: String, update: @escaping (String) -> Void) {
        if activeID == id { stop(); return }
        stop()
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self.fail(id, "音声認識が許可されていません。設定 → プライバシーとセキュリティ → 音声認識 で Swift Playgrounds を許可してください。")
                    return
                }
                AVAudioApplication.requestRecordPermission { ok in
                    DispatchQueue.main.async {
                        guard ok else {
                            self.fail(id, "マイクが許可されていません。設定 → プライバシーとセキュリティ → マイク で Swift Playgrounds を許可してください。")
                            return
                        }
                        self.start(id: id, base: base, update: update)
                    }
                }
            }
        }
    }

    private func fail(_ id: UUID, _ message: String) {
        errorText = message
        errorID = id
    }

    private func start(id: UUID, base: String, update: @escaping (String) -> Void) {
        guard let recognizer = recognizer, recognizer.isAvailable else {
            fail(id, "今は音声認識が使えません（ネットにつながっているか確認してください）。")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                req.append(buffer)
            }
            engine.prepare()
            try engine.start()
            request = req
            activeID = id

            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                DispatchQueue.main.async {
                    guard let self = self, self.activeID == id else { return }
                    if let text = text { update(base + text) }
                    if error != nil || isFinal { self.stop() }
                }
            }
        } catch {
            stop()
            fail(id, "録音を開始できませんでした。")
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        activeID = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// 入力欄の横に置く 🎤（音声入力）と 📋（貼り付け）ボタン
struct AssistButtons: View {
    @Binding var text: String
    @ObservedObject private var dict = Dictation.shared
    @State private var id = UUID()

    var body: some View {
        let recording = dict.activeID == id
        HStack(spacing: 6) {
            Button {
                dict.toggle(id: id, base: text) { text = $0 }
            } label: {
                Image(systemName: recording ? "mic.fill" : "mic")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(recording ? Color.red : Color.accentColor)
                    .frame(width: 32, height: 30)
                    .background(Circle().fill(recording ? Color.red.opacity(0.15) : Color.clear))
            }
            .buttonStyle(.borderless)

            PasteButton(payloadType: String.self) { strings in
                guard let s = strings.first else { return }
                DispatchQueue.main.async { text += s }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .controlSize(.small)
        }
        .onDisappear { if dict.activeID == id { dict.stop() } }
        .alert("入力できませんでした", isPresented: Binding(
            get: { dict.errorID == id },
            set: { if !$0 { dict.errorID = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(dict.errorText)
        }
    }
}
