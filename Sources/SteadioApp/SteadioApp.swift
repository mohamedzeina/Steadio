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
            DeviceMenu(model: state.menu, loginItem: state.loginItem)
                .onAppear {
                    state.start()
                    state.loginItem.refresh()
                }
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

/// Outputs and inputs, the current one checked; click to switch.
struct DeviceMenu: View {
    let model: DeviceMenuModel
    let loginItem: LoginItem

    var body: some View {
        if let error = model.lastError {
            Text(error)
            Divider()
        }
        section("Output", role: .output)
        Divider()
        section("Input", role: .input)
        Divider()
        Toggle("Open at Login", isOn: Binding(
            get: { loginItem.isEnabled || loginItem.needsApproval },
            set: { loginItem.set(enabled: $0) }
        ))
        if loginItem.needsApproval {
            Button("Allow in System Settings…") { loginItem.openSystemSettings() }
        }
        if let error = loginItem.lastError {
            Text(error)
        }
        Divider()
        SettingsButton()
        Text("Steadio \(Steadio.version)")
        Button("Quit Steadio") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    @ViewBuilder
    private func section(_ title: String, role: DefaultRole) -> some View {
        Section(title) {
            let hardware = model.hardware(for: role)
            if hardware.isEmpty {
                Text("No \(title.lowercased()) devices")
            }
            ForEach(hardware) { device in
                item(device, role: role)
            }
            let virtual = model.virtual(for: role)
            if !virtual.isEmpty {
                Menu("Virtual devices") {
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
struct SettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Settings…") {
            openSettings()
            // The window exists after this run loop turn; then raise it.
            DispatchQueue.main.async {
                NSApp.activate()
                let window = NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
                window?.makeKeyAndOrderFront(nil)
                window?.orderFrontRegardless()
            }
        }
        .keyboardShortcut(",")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Inside Steadio.app, LSUIElement already keeps it out of the Dock.
        // This does the same when the binary is run straight from .build.
        NSApp.setActivationPolicy(.accessory)
    }
}
