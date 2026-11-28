import SwiftUI

@main
struct KeyboardTestApp: App {
    @State private var text = ""
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 20) {
                Text("キーボードのテスト").font(.title)
                TextField("ここを指でタップ", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 400)
                Text("入力: \(text)")
            }
            .padding()
        }
    }
}
