import SwiftUI

@main
struct OmnichiBookApp: App {
    @StateObject private var store = Store()
    @StateObject private var ui = UIState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(ui)
        }
    }
}
