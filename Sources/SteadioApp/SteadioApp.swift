import AppKit
import SteadioCore
import SwiftUI

/// The menu bar app.
@main
struct SteadioApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            DeviceMenu(state: state)
                .onAppear { state.start() }
        } label: {
            // The label exists from launch, so it starts everything.
            MenuBarIcon(state: state)
                .task { state.start() }
        }

        Settings {
            SettingsView(state: state)
        }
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

/// The menu: what Steadio is keeping and why, a pause switch, and
/// manual switching for the odd time it's needed. Picking devices by hand
/// is the Sound menu's job; Steadio's is keeping them where you want.
struct DeviceMenu: View {
    let state: AppState
    private var model: DeviceMenuModel { state.menu }

    var body: some View {
        if let error = model.lastError {
            Text(error)
            Divider()
        }
        Section(header) {
            status("Output", .output)
            status("Input", .input)
        }
        if let until = state.pausedUntil, state.isPaused {
            Divider()
            Button("Resume Now (paused until \(until.formatted(date: .omitted, time: .shortened)))") {
                state.resume()
            }
        } else if isSetUp {
            Divider()
            Button("Pause for 1 Hour") { state.pause(for: .seconds(3600)) }
        }
        Divider()
        switchMenu("Switch Output", role: .output)
        switchMenu("Switch Input", role: .input)
        Divider()
        SettingsButton()
        Button("Quit Steadio") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Something is ranked, so Steadio has something to keep.
    private var isSetUp: Bool {
        !state.settings.priorities.output.isEmpty || !state.settings.priorities.input.isEmpty
    }

    private var header: String {
        if state.isPaused { return "Steadio is paused" }
        return isSetUp ? "Steadio is keeping" : "Not set up yet · rank devices in Settings"
    }

    /// "Output: AirPods Pro" with why underneath. Opens Settings.
    private func status(_ title: String, _ role: DefaultRole) -> some View {
        let status = state.status(role)
        return SettingsButton {
            Text("\(title): \(status.deviceName ?? "None")")
            Text(status.detail)
        }
    }

    private func switchMenu(_ title: String, role: DefaultRole) -> some View {
        Menu(title) {
            let hardware = model.hardware(for: role)
            if hardware.isEmpty {
                Text("No \(role == .input ? "input" : "output") devices")
            }
            ForEach(hardware) { device in item(device, role: role) }
            let virtual = model.virtual(for: role)
            if !virtual.isEmpty {
                Divider()
                Section("Virtual devices") {
                    ForEach(virtual) { device in item(device, role: role) }
                }
            }
        }
    }

    /// A Toggle renders as a checkmarked menu item.
    private func item(_ device: AudioDevice, role: DefaultRole) -> some View {
        Toggle(device.name, isOn: Binding(
            get: { model.isCurrent(device, for: role) },
            set: { isOn in if isOn { model.select(device, for: role) } }
        ))
    }
}

/// Opens Settings and brings it to the front. A menu bar app isn't
/// active, so without `activate` the window opens behind other apps.
struct SettingsButton<Label: View>: View {
    @Environment(\.openSettings) private var openSettings
    private let label: Label
    private let isMain: Bool

    init(@ViewBuilder label: () -> Label) {
        self.label = label()
        isMain = false
    }

    var body: some View {
        let button = Button {
            openSettings()
            // The window exists after this run loop turn; then raise it.
            DispatchQueue.main.async {
                NSApp.activate()
                let window = NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
                window?.makeKeyAndOrderFront(nil)
                window?.orderFrontRegardless()
            }
        } label: {
            label
        }
        if isMain {
            button.keyboardShortcut(",")
        } else {
            button
        }
    }
}

extension SettingsButton where Label == Text {
    /// The menu's "Settings…" item, with ⌘,.
    init() {
        label = Text("Settings…")
        isMain = true
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Inside Steadio.app, LSUIElement already keeps it out of the Dock.
        // This does the same when the binary is run straight from .build.
        NSApp.setActivationPolicy(.accessory)
    }
}
