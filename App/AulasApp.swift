import SwiftUI

@main
struct AulasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Aulas", id: "main") {
            ContentView().environment(model)
        }
        .defaultSize(width: 760, height: 560)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Atualizar") { Task { await model.refresh() } }
                    .keyboardShortcut("r")
                    .disabled(!model.isSignedIn || model.isBusy)
            }
        }

        Settings { SettingsView().environment(model) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Stay running so the widgets keep getting fresh data.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
