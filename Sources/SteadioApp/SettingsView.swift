import AppKit
import SteadioCore
import SwiftUI

/// The settings window (S-23). Devices and Rules fill in with M3 and M5.
struct SettingsView: View {
    let model: DeviceMenuModel
    let loginItem: LoginItem

    var body: some View {
        TabView {
            GeneralTab(loginItem: loginItem)
                .tabItem { Label("General", systemImage: "gearshape") }
            DevicesTab(model: model)
                .tabItem { Label("Devices", systemImage: "hifispeaker.2") }
            RulesTab()
                .tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }
            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 360)
    }
}

private struct GeneralTab: View {
    let loginItem: LoginItem

    var body: some View {
        Form {
            Toggle("Open Steadio at login", isOn: Binding(
                get: { loginItem.isEnabled || loginItem.needsApproval },
                set: { loginItem.set(enabled: $0) }
            ))
            if loginItem.needsApproval {
                LabeledContent("macOS needs your OK") {
                    Button("Open Login Items…") { loginItem.openSystemSettings() }
                }
            }
            if let error = loginItem.lastError {
                Text(error).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .onAppear { loginItem.refresh() }
    }
}

private struct DevicesTab: View {
    let model: DeviceMenuModel

    var body: some View {
        Form {
            Section("Outputs") { rows(for: .output) }
            Section("Inputs") { rows(for: .input) }
            Section {
                Text("Soon: rank these, and Steadio will always use your top connected device.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func rows(for role: DefaultRole) -> some View {
        let devices = model.hardware(for: role)
        if devices.isEmpty {
            Text("None connected").foregroundStyle(.secondary)
        }
        ForEach(devices) { device in
            HStack {
                Label(device.name, systemImage: role == .output
                      ? symbolNames(forOutput: device).first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil } ?? "speaker.wave.2"
                      : "mic")
                Spacer()
                if model.isCurrent(device, for: role) {
                    Text("In use").foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct RulesTab: View {
    var body: some View {
        ContentUnavailableView(
            "No rules yet",
            systemImage: "list.bullet.rectangle",
            description: Text("Rules like \u{201C}when Zoom is running, use the headset\u{201D} are coming.")
        )
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Steadio").font(.title.bold())
            Text("Version \(Steadio.version)").foregroundStyle(.secondary)
            Text("Keeps your audio devices where you want them.")
            Link("github.com/mohamedzeina/Steadio", destination: URL(string: "https://github.com/mohamedzeina/Steadio")!)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
