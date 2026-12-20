import AppKit
import SwiftUI

@MainActor
final class MixHubAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure foreground window, custom Dock icon, and menu bar behavior when launched via Xcode or `swift run MixHubApp`.
        NSApp.setActivationPolicy(.regular)
        if let icon = MixHubBranding.dockIconNSImage ?? MixHubBranding.logoNSImage {
            NSApp.applicationIconImage = icon
        }
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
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
