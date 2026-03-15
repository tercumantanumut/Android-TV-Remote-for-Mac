import SwiftUI

@main
struct AndroidTVRemoteApp: App {
    init() {
        LocalBridgeServer.shared.applyStoredConfiguration()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 980, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }

        Settings {
            BridgeSettingsView()
        }
    }
}
