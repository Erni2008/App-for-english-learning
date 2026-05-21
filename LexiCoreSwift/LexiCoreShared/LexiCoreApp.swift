import SwiftUI

@main
struct LexiCoreApp: App {
    @StateObject private var store = LexiCoreStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    store.load()
                }
        }
    }
}
