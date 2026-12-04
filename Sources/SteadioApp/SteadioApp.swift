import AppKit
import SteadioCore
import SwiftUI

/// The menu bar app.
@main
struct SteadioApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = DeviceMenuModel(audio: CoreAudioSystem())

    var body: some Scene {
        MenuBarExtra {
            DeviceMenu(model: model)
                .onAppear { model.start() }
        } label: {
            MenuBarIcon(model: model)
                .task { model.start() }
        }
    }
}

/// A picture of the current output: AirPods, headphones, a display…
struct MenuBarIcon: View {
    let model: DeviceMenuModel

    var body: some View {
        let output = model.currentDevice(for: .output)
        let symbol = symbolNames(forOutput: output).first {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil
        } ?? "speaker.wave.2"
        Image(systemName: symbol)
            .accessibilityLabel(output.map { "Steadio, output: \($0.name)" } ?? "Steadio, no output")
    }
}

/// Outputs and inputs, the current one checked; click to switch.
struct DeviceMenu: View {
    let model: DeviceMenuModel

    var body: some View {
        if let error = model.lastError {
            Text(error)
            Divider()
        }
        section("Output", role: .output)
        Divider()
        section("Input", role: .input)
        Divider()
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Inside Steadio.app, LSUIElement already keeps it out of the Dock.
        // This does the same when the binary is run straight from .build.
        NSApp.setActivationPolicy(.accessory)
    }
}
