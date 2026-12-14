import SwiftUI

@main
struct DespiertaApp: App {
    @State private var store = AlarmStore()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .preferredColorScheme(.dark)
                .task { await store.observeAlarms() }
        }
    }
}
