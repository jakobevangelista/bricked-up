import SwiftUI

@main
struct NFCBrickApp: App {
    @State private var store = BrickStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        store.refreshFromDisk()
                    }
                }
        }
    }
}
