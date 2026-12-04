import AppKit
import SteadioCore
import SwiftUI

/// The settings window (S-23). Devices and Rules fill in with M3 and M5.
struct SettingsView: View {
    let state: AppState

    var body: some View {
        TabView {
            GeneralTab(loginItem: state.loginItem)
                .tabItem { Label("General", systemImage: "gearshape") }
            DevicesTab(state: state)
                .tabItem { Label("Devices", systemImage: "hifispeaker.2") }
            RulesTab()
                .tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }
            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 560, height: 440)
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

/// Rank devices per role (S-33). Steadio uses the highest-ranked one
/// that's connected; unranked devices are never chosen automatically.
private struct DevicesTab: View {
    let state: AppState
    @State private var role: DefaultRole = .output

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("", selection: $role) {
                Text("Output").tag(DefaultRole.output)
                Text("Input").tag(DefaultRole.input)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 240)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)

            List {
                Section {
                    let ranked = state.settings.ranked(role, connected: state.menu.devices)
                    if ranked.isEmpty {
                        Text("Nothing ranked yet, so macOS chooses. Add devices below.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(ranked.enumerated()), id: \.element.id) { index, row in
                        RankedRow(index: index, row: row, role: role, state: state)
                    }
                    .onMove { source, destination in
                        state.settings.priorities.move(role, fromOffsets: source, toOffset: destination)
                        state.applyPriorities()
                    }
                } header: {
                    Text("Priority — drag to reorder")
                } footer: {
                    Text(role == .input
                         ? "Rank your best mic first to keep it when AirPods connect."
                         : "Steadio switches to the highest-ranked device that's connected.")
                        .foregroundStyle(.secondary)
                }

                let unranked = state.menu.hardware(for: role).filter { !state.settings.priorities[role].contains($0.uid) }
                if !unranked.isEmpty {
                    Section("Not ranked") {
                        ForEach(unranked) { device in
                            HStack {
                                DeviceLabel(name: device.name, symbol: symbol(for: device, role: role))
                                Spacer()
                                Button("Add") {
                                    state.settings.noteNames(of: [device])
                                    state.settings.priorities.append(device.uid, for: role)
                                    state.applyPriorities()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct RankedRow: View {
    let index: Int
    let row: RankedDevice
    let role: DefaultRole
    let state: AppState

    var body: some View {
        HStack {
            Text("\(index + 1)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 18, alignment: .trailing)
            // Offline devices are pictured from their saved name.
            let device = state.menu.devices.first { $0.uid == row.uid }
                ?? AudioDevice(uid: row.uid, name: row.name, transport: .unknown, inputChannels: 1, outputChannels: 1)
            DeviceLabel(name: row.name, symbol: symbol(for: device, role: role))
                .opacity(row.isConnected ? 1 : 0.5)
            Spacer()
            if state.menu.defaults[role] == row.uid {
                Text("In use").foregroundStyle(.secondary)
            } else if !row.isConnected {
                Text("Offline").foregroundStyle(.tertiary)
            }
            Button {
                state.settings.priorities.remove(row.uid, from: role)
                state.applyPriorities()
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Stop ranking \(row.name)")
        }
    }
}

private struct DeviceLabel: View {
    let name: String
    let symbol: String

    var body: some View {
        Label(name, systemImage: symbol)
    }
}

/// The symbol for a device row: the output's picture, or a mic.
private func symbol(for device: AudioDevice?, role: DefaultRole) -> String {
    guard role == .output else { return "mic" }
    return symbolNames(forOutput: device).first {
        NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil
    } ?? "speaker.wave.2"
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
