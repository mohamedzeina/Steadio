import AppKit
import SteadioCore
import SwiftUI

/// The menu bar panel: what Steadio is keeping and why, pause, and manual
/// switching tucked away for the odd time it's needed. Picking devices by
/// hand is the Sound menu's job; Steadio's is keeping them where you want.
struct MenuPanel: View {
    let state: AppState
    @Environment(\.openSettings) private var openSettings
    @State private var expanded: DefaultRole?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Something for Steadio to keep: a ranking, or a rule that's on.
    private var isSetUp: Bool {
        !state.settings.priorities.output.isEmpty || !state.settings.priorities.input.isEmpty
            || state.settings.rules.contains { $0.isEnabled }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if let error = state.menu.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }

            if !isSetUp {
                SetUpCard {
                    NSApp.keyWindow?.orderOut(nil)
                    state.showWelcome()
                }
            }

            VStack(spacing: 2) {
                ForEach([DefaultRole.output, .input], id: \.self) { role in
                    RoleRow(state: state, role: role, isExpanded: expanded == role,
                            toggle: { toggle(role) }, show: { show(.devices, role: $0) })
                }
            }

            if isSetUp && state.settings.autoSwitch {
                Divider().padding(.horizontal, 4)
                PauseRow(state: state)
            }

            Divider().padding(.horizontal, 4)
            HStack {
                Button("Settings…") { show(.general) }
                    .keyboardShortcut(",")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 6)
        }
        .padding(12)
        .frame(width: 330)
        .task { await state.batteries.refresh() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Steadio").font(.headline)
            Spacer()
            let (label, color): (String, Color) = !state.settings.autoSwitch ? ("Off", .secondary)
                : state.isPaused ? ("Paused", .orange)
                : isSetUp ? ("Active", .green) : ("Not set up", .secondary)
            StatusBadge(label: label, color: color)
        }
        .padding(.horizontal, 6)
    }

    private func toggle(_ role: DefaultRole) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { expanded = expanded == role ? nil : role }
    }

    /// Open Settings at `tab` (and `role` on the Devices tab), in front.
    private func show(_ tab: SettingsTab, role: DefaultRole? = nil) {
        state.settingsTab = tab
        if let role { state.devicesRole = role }
        // Close the panel first; it would otherwise sit over Settings.
        NSApp.keyWindow?.orderOut(nil)
        openSettings()
        DispatchQueue.main.async {
            NSApp.activate()
            let window = NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
            window?.makeKeyAndOrderFront(nil)
            window?.orderFrontRegardless()
        }
    }
}

/// One role's card: the device in use and why, a button to undo a manual
/// pick or a back-off, and the devices to switch to by hand. Its own view,
/// so it redraws on its own instead of with the whole panel (S-66).
private struct RoleRow: View {
    let state: AppState
    let role: DefaultRole
    let isExpanded: Bool
    let toggle: () -> Void
    let show: (DefaultRole) -> Void

    var body: some View {
        let status = state.status(role)
        let device = state.menu.currentDevice(for: role)
        VStack(spacing: 2) {
            card(status, device: device)
            if let action = rowAction(for: status.reason) {
                // A tinted pill under the text, like Control Center's.
                HStack {
                    Button(action: action.run) {
                        Label(action.title, systemImage: action.symbol)
                    }
                    .buttonStyle(PillButtonStyle())
                    Spacer()
                }
                .padding(.leading, 42) // under the text, past the 26 pt tile
                .padding(.top, -2)
                .padding(.bottom, 6)
            }
            if isExpanded {
                DeviceList(state: state, role: role)
                    .padding(.leading, 24)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// The device in use, why, and the chevron that shows the device list.
    private func card(_ status: RoleStatus, device: AudioDevice?) -> some View {
        HStack(spacing: 10) {
            Button { show(role) } label: {
                HStack(spacing: 10) {
                    if let device {
                        DeviceTile(device: device, role: role, size: 26, circle: true, color: .accentColor)
                    } else {
                        Image(systemName: role == .input ? "mic.slash" : "speaker.slash")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 26, height: 26)
                            .background(.quaternary, in: Circle())
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(role == .input ? "Input" : "Output")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(status.deviceName ?? "None")
                            .lineLimit(1)
                        // Grey text stays readable on the glass; a coloured
                        // icon marks what needs attention, like the Sound menu.
                        if needsAttention(status.reason) {
                            WarningLine(text: status.detail, symbol: "exclamationmark.triangle.fill")
                        } else {
                            Text(status.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if role == .input, showsCallQualityHint(status.reason, input: device) {
                            WarningLine(text: "Sound drops to call quality", symbol: "waveform.badge.exclamationmark")
                                .help("Bluetooth headphones play in low quality while their mic is in use. Rank your Mac's mic first to keep full quality.")
                        }
                        if let levels = batteryLevels(for: role, device: device) {
                            BatteryLine(levels: levels, deviceName: device?.name ?? "")
                                .padding(.top, 1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PanelRowStyle())
            // One sentence for VoiceOver instead of five separate lines.
            .accessibilityLabel("\(role.label): \(status.deviceName ?? "none")")
            .accessibilityValue(spokenStatus(status, role: role, device: device))
            .accessibilityHint("Opens \(role.label.lowercased()) priorities in Settings")
            .help(status.reason == .noRankedDeviceConnected
                  ? "None of your ranked devices is connected, so macOS chooses until one is."
                  : "Choose \(role == .input ? "input" : "output") priorities in Settings")

            Button(action: toggle) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(isExpanded ? "Hide devices" : "Switch \(role == .input ? "input" : "output") by hand")
            .accessibilityLabel(isExpanded ? "Hide \(role.label.lowercased()) devices"
                                           : "Show \(role.label.lowercased()) devices")
        }
    }

    /// The card's lines as one spoken value.
    private func spokenStatus(_ status: RoleStatus, role: DefaultRole, device: AudioDevice?) -> String {
        var parts = [status.detail]
        if role == .input, showsCallQualityHint(status.reason, input: device) {
            parts.append("Sound drops to call quality")
        }
        if let levels = batteryLevels(for: role, device: device), !levels.spokenDescription.isEmpty {
            parts.append(levels.spokenDescription)
        }
        return parts.joined(separator: ". ")
    }

    /// Levels for the card, shown once per headset: on the output card,
    /// and on the input card only when it's a different device.
    private func batteryLevels(for role: DefaultRole, device: AudioDevice?) -> BatteryLevels? {
        guard let levels = state.batteries.levels(for: device) else { return nil }
        if role == .input,
           let output = state.menu.currentDevice(for: .output),
           BluetoothBattery.address(of: output) == device.flatMap(BluetoothBattery.address) {
            return nil
        }
        return levels
    }

    /// The AirPods mic is in use and lowering their sound, but you didn't
    /// rank it, pick it, or have no other mic (S-42).
    private func showsCallQualityHint(_ reason: RoleStatus.Reason, input: AudioDevice?) -> Bool {
        switch reason {
        case .macOSChoice, .noRankedDeviceConnected, .differsFromRanking, .paused, .off:
            CallQuality.headsetMicLowersPlayback(input: input, output: state.menu.currentDevice(for: .output))
        default:
            false
        }
    }

    /// A button under the card when there's something to undo.
    private func rowAction(for reason: RoleStatus.Reason) -> (title: String, symbol: String, run: () -> Void)? {
        switch reason {
        case .manualPick: ("Use My Ranking", "arrow.uturn.backward", { state.useRanking(for: role) })
        case .backedOff: ("Try Again", "arrow.clockwise", { state.retry(role) })
        default: nil
        }
    }

    private func needsAttention(_ reason: RoleStatus.Reason) -> Bool {
        switch reason {
        // Nothing ranked being around is normal, not a problem.
        case .differsFromRanking, .backedOff, .fallback, .ruleWants: true
        default: false
        }
    }
}

/// The devices for a role, to switch to by hand.
private struct DeviceList: View {
    let state: AppState
    let role: DefaultRole

    var body: some View {
        VStack(spacing: 0) {
            ForEach(state.menu.hardware(for: role) + state.menu.virtual(for: role)) { device in
                let current = state.menu.isCurrent(device, for: role)
                Button { state.pick(device, for: role) } label: {
                    HStack(spacing: 10) {
                        DeviceTile(device: device, role: role, size: 20, circle: true,
                                   color: current ? .accentColor : .gray)
                        Text(device.name).lineLimit(1)
                        Spacer(minLength: 0)
                        if current {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PanelRowStyle(compact: true))
                .accessibilityLabel(device.name)
                .accessibilityAddTraits(current ? .isSelected : [])
                .accessibilityHint("Switches \(role.label.lowercased()) to this device")
            }
        }
    }
}

/// "● Active" in the panel's header.
private struct StatusBadge: View {
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.quaternary.opacity(0.6), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(label)")
        .accessibilityAddTraits(.isStaticText)
    }
}

/// "◖ 98%  ◗ 100%  ▭ 19%", like the Sound menu: plain secondary text.
/// Only an earbud about to run out (10% or less) turns red; the case
/// never does, since it isn't what you're listening on.
private struct BatteryLine: View {
    let levels: BatteryLevels
    let deviceName: String

    var body: some View {
        HStack(spacing: 10) {
            let pro = deviceName.localizedCaseInsensitiveContains("AirPods Pro")
            if let left = levels.left { item(pro ? "airpodpro.left" : "airpod.left", left, "Left", warns: true) }
            if let right = levels.right { item(pro ? "airpodpro.right" : "airpod.right", right, "Right", warns: true) }
            if let main = levels.main { item("headphones", main, "Battery", warns: true) }
            if let chargingCase = levels.chargingCase {
                item(pro ? "airpodspro.chargingcase.wireless" : "airpods.chargingcase", chargingCase, "Case", warns: false)
            }
        }
        .font(.caption.monospacedDigit())
    }

    private func item(_ symbol: String, _ percent: Int, _ label: String, warns: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text("\(percent)%")
        }
        .foregroundStyle(warns && percent <= 10 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(percent) percent")
    }
}

/// A status line that needs attention: readable grey text after a
/// coloured icon.
private struct WarningLine: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 4) {
            if symbol == "exclamationmark.triangle.fill" {
                // The yellow warning triangle macOS uses everywhere.
                Image(systemName: symbol).symbolRenderingMode(.multicolor)
            } else {
                // A grey symbol with an orange badge (the badge is the
                // symbol's first layer).
                Image(systemName: symbol)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.orange, .secondary)
            }
            Text(text)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .lineLimit(1)
    }
}

/// Shown until something is ranked: the one thing worth doing first.
private struct SetUpCard: View {
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "mic.badge.plus")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 6) {
                Text("Keep your mic when AirPods connect")
                    .font(.callout.weight(.semibold))
                Text("Rank your devices and Steadio keeps them in place.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Set Up…", action: action)
                    .prominentButtonStyle()
                    .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct PauseRow: View {
    let state: AppState

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Pause for 1 hour")
                if let until = state.pausedUntil, state.isPaused {
                    Text("Resumes at \(until.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Let macOS choose for a while")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityHidden(true) // the switch below says it all
            Spacer(minLength: 0)
            // The switch sits at the trailing edge, in line with the chevrons.
            Toggle("Pause for 1 hour", isOn: Binding(
                get: { state.isPaused },
                set: { $0 ? state.pause(for: .seconds(3600)) : state.resume() }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityHint(state.isPaused ? "Paused until \(state.pausedUntil?.formatted(date: .omitted, time: .shortened) ?? "later")"
                                              : "Lets macOS choose devices for an hour")
        }
        .padding(.horizontal, 6)
    }
}

/// A small filled accent capsule for an action on a card.
private struct PillButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            // Solid accent: a pale tint was too faint on the glass.
            .background(Color.accentColor, in: Capsule())
            .brightness(configuration.isPressed ? -0.12 : hovering ? -0.06 : 0)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// A full-width row that highlights on hover, like Control Center rows.
private struct PanelRowStyle: ButtonStyle {
    var compact = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6)
            .padding(.vertical, compact ? 4 : 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.07 : 0))
            )
            .onHover { hovering = $0 }
    }
}

extension View {
    /// The filled accent button: glass on macOS 26 and later.
    @ViewBuilder
    func prominentButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}
