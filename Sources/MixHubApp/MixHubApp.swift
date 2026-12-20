import AppKit
import SwiftUI

final class MixHubAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure foreground window + menu bar behavior when launched via `swift run MixHubApp`.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct MixHubApp: App {
    @NSApplicationDelegateAdaptor(MixHubAppDelegate.self) private var appDelegate
    @State private var store = HubStore()

    var body: some Scene {
        WindowGroup("MixHub", id: "main-dashboard") {
            MainContentView()
                .environment(store)
        }
        .defaultSize(width: 1160, height: 740)

        MenuBarExtra("MixHub", systemImage: "sparkles.rectangle.stack") {
            MenuBarPopoverView()
                .environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}
