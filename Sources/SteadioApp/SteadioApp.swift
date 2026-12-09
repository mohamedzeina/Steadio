import AppIntents
import AppKit
import SteadioCore
import SwiftUI

/// The menu bar app.
@main
struct SteadioApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var state: AppState

    init() {
        let state = AppState()
        _state = State(initialValue: state)
        // Shortcuts and Spotlight actions (S-65) reach the same state.
        AppDependencyManager.shared.add(dependency: state)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(state: state)
                .onAppear { state.start() }
        } label: {
            // The label exists from launch, so it starts everything.
            MenuBarIcon(state: state)
                .task { state.start() }
        }

        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(state: state)
        }
        .defaultSize(width: 560, height: 540)
        .windowResizability(.contentSize)
    }
}

/// Steadio's knob, or a picture of the current output, as chosen in
/// Settings → General.
struct MenuBarIcon: View {
    let state: AppState

    var body: some View {
        let output = state.menu.currentDevice(for: .output)
        Group {
            if state.settings.menuBarIcon == .steadio, let glyph = Self.glyph {
                Image(nsImage: glyph)
            } else {
                Image(systemName: symbolNames(forOutput: output).first {
                    NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil
                } ?? "speaker.wave.2")
            }
        }
        .accessibilityLabel(output.map { "Steadio, output: \($0.name)" } ?? "Steadio, no output")
    }

    /// The knob as a template image, so macOS tints it for the menu bar.
    /// Missing when the binary runs outside Steadio.app.
    private static let glyph: NSImage? = {
        guard let image = Bundle.main.image(forResource: "MenuBarGlyph") else { return nil }
        image.isTemplate = true
        return image
    }()
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Two copies would fight over the same devices, so a second one leaves.
        if let other = Self.otherInstance() {
            other.activate()
            exit(0)
        }
        // Inside Steadio.app, LSUIElement already keeps it out of the Dock.
        // This does the same when the binary is run straight from .build.
        NSApp.setActivationPolicy(.accessory)
    }

    /// Another running Steadio.app, if there is one. A copy pointed at test
    /// settings (`STEADIO_SETTINGS`) may run alongside, for checks.
    private static func otherInstance() -> NSRunningApplication? {
        guard ProcessInfo.processInfo.environment["STEADIO_SETTINGS"] == nil,
              let id = Bundle.main.bundleIdentifier else { return nil }
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0.processIdentifier != me && !$0.isTerminated }
    }
}
