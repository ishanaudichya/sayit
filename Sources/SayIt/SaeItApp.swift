import SwiftUI

@main
struct SaeItApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environment(AppController.shared)
        } label: {
            Image(systemName: "waveform.circle.fill")
        }

        Window("SaeIt", id: WindowID.main) {
            MainWindowView()
                .environment(AppController.shared)
                .frame(minWidth: 840, minHeight: 560)
        }
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unifiedCompact)
        .defaultSize(width: 960, height: 640)
        .defaultLaunchBehavior(.presented)

        Settings {
            SettingsPage()
                .environment(AppController.shared)
                .frame(width: 470, height: 560)
                .containerBackground(Theme.ground, for: .window)
        }
    }
}

enum WindowID {
    static let main = "main"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            AppController.shared.start()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in
            AppController.shared.refreshPermissions()
        }
    }
}

struct MenuContent: View {
    @Environment(AppController.self) private var app
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open SaeIt") {
            openWindow(id: WindowID.main)
            NSApp.activate(ignoringOtherApps: true)
        }
        SettingsLink {
            Text("Settings…")
        }
        Divider()
        Button("Quit SaeIt") {
            NSApp.terminate(nil)
        }
    }
}
