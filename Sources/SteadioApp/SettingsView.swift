import AppKit
import SteadioCore
import SwiftUI

/// The settings window (S-23). Devices and Rules fill in with M3 and M5.
struct SettingsView: View {
    let state: AppState

    var body: some View {
        TabView {
            GeneralTab(state: state)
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
    @Bindable var state: AppState
    private var loginItem: LoginItem { state.loginItem }

    var body: some View {
        Form {
            Section {
                Picker("Menu bar icon", selection: $state.settings.menuBarIcon) {
                    Text("Steadio").tag(MenuBarIconStyle.steadio)
                    Text("Current output").tag(MenuBarIconStyle.currentOutput)
                }
            } footer: {
                Text("\u{201C}Current output\u{201D} pictures the device you\u{2019}re listening on. macOS shows its own icon for AirPods, so the two can look alike.")
                    .foregroundStyle(.secondary)
            }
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
        let ranked = state.settings.ranked(role, connected: state.menu.devices)
        let available = state.menu.hardware(for: role).filter { !state.settings.priorities[role].contains($0.uid) }

        Form {
            Section {
                Picker("Devices for", selection: $role) {
                    Text("Output").tag(DefaultRole.output)
                    Text("Input").tag(DefaultRole.input)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(role == .input
                     ? "Put your best mic first to keep it when AirPods connect. Using the AirPods mic also lowers their sound quality."
                     : "Steadio switches to the highest-ranked device that's connected.")
                    .foregroundStyle(.secondary)
            }

            Section("Priority") {
                if ranked.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing ranked yet")
                            Text("macOS chooses for now. Add a device below.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(Array(ranked.enumerated()), id: \.element.id) { index, row in
                    RankedRow(index: index, count: ranked.count, row: row, role: role, state: state)
                }
                .onMove { source, destination in
                    state.settings.priorities.move(role, fromOffsets: source, toOffset: destination)
                    state.applyPriorities()
                }
            }

            if !available.isEmpty {
                Section("Available") {
                    ForEach(available) { device in
                        HStack(spacing: 12) {
                            DeviceTile(device: device, role: role)
                            DeviceText(name: device.name, status: state.menu.isCurrent(device, for: role) ? .inUse : .connected)
                            Spacer()
                            Button("Add") {
                                state.settings.noteNames(of: [device])
                                state.settings.priorities.append(device.uid, for: role)
                                state.applyPriorities()
                            }
                            .modernButtonStyle()
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .animation(.default, value: state.settings.priorities)
    }
}

private struct RankedRow: View {
    let index: Int
    let count: Int
    let row: RankedDevice
    let role: DefaultRole
    let state: AppState

    var body: some View {
        // Offline devices are pictured from their saved name.
        let device = state.menu.devices.first { $0.uid == row.uid }
            ?? AudioDevice(uid: row.uid, name: row.name, transport: .unknown, inputChannels: 1, outputChannels: 1)
        let status: DeviceText.Status = state.menu.defaults[role] == row.uid ? .inUse : row.isConnected ? .connected : .offline

        HStack(spacing: 12) {
            Text("\(index + 1)")
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 16)
            DeviceTile(device: device, role: role)
                .saturation(row.isConnected ? 1 : 0)
                .opacity(row.isConnected ? 1 : 0.6)
            DeviceText(name: row.name, status: status)
            Spacer()
            HStack(spacing: 2) {
                move("chevron.up", by: -1, disabled: index == 0, help: "Move up")
                move("chevron.down", by: 1, disabled: index == count - 1, help: "Move down")
                Button {
                    state.settings.priorities.remove(row.uid, from: role)
                    state.applyPriorities()
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help("Stop ranking \(row.name)")
            }
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(index + 1). \(row.name), \(status.label)")
    }

    private func move(_ symbol: String, by offset: Int, disabled: Bool, help: String) -> some View {
        Button {
            // onMove semantics: dropping "before" index + 2 moves down one.
            let destination = offset < 0 ? index - 1 : index + 2
            state.settings.priorities.move(role, fromOffsets: IndexSet(integer: index), toOffset: destination)
            state.applyPriorities()
        } label: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
        .help(help)
    }
}

/// The device's picture on a coloured tile, like System Settings rows.
private struct DeviceTile: View {
    let device: AudioDevice
    let role: DefaultRole

    var body: some View {
        Image(systemName: symbol(for: device, role: role))
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var tint: Color {
        switch device.transport {
        case .builtIn: .gray
        case .bluetooth, .bluetoothLE: .blue
        case .hdmi, .displayPort, .thunderbolt: .purple
        case .airPlay: .teal
        case .usb, .pci, .fireWire: .orange
        case .continuityCamera: .green
        case .virtual, .aggregate: .indigo
        case .unknown: role == .input ? .orange : .blue
        }
    }
}

private struct DeviceText: View {
    enum Status {
        case inUse, connected, offline
        var label: String {
            switch self {
            case .inUse: "In use"
            case .connected: "Connected"
            case .offline: "Not connected"
            }
        }
    }

    let name: String
    let status: Status

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name)
                .lineLimit(1)
                .foregroundStyle(status == .offline ? .secondary : .primary)
            HStack(spacing: 4) {
                if status == .inUse {
                    Circle().fill(.green).frame(width: 6, height: 6)
                }
                Text(status.label)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private extension View {
    /// Glass buttons on macOS 26 and later, bordered before.
    @ViewBuilder
    func modernButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

/// The symbol for a device row: the output's picture, or a mic.
private func symbol(for device: AudioDevice?, role: DefaultRole) -> String {
    guard role == .output else { return device?.transport == .continuityCamera ? "iphone" : "mic.fill" }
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
