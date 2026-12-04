import AppKit
import SteadioCore
import SwiftUI

/// The menu bar app. For now just a skeleton (S-04); the device menu is
/// S-20 and an icon that follows the current output is S-21.
@main
struct SteadioApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Steadio", systemImage: "hifispeaker") {
            Text("Steadio \(Steadio.version)")
            Divider()
            Button("Quit Steadio") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Inside Steadio.app, LSUIElement already keeps it out of the Dock.
        // This does the same when the binary is run straight from .build.
        NSApp.setActivationPolicy(.accessory)
    }
}
