import AppKit
import SteadioCore
import SwiftUI

/// The settings window (S-23). Devices and Rules fill in with M3 and M5.
struct SettingsView: View {
    @Bindable var state: AppState

    var body: some View {
        TabView(selection: $state.settingsTab) {
            GeneralTab(state: state)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            DevicesTab(state: state)
                .tabItem { Label("Devices", systemImage: "hifispeaker.2") }
                .tag(SettingsTab.devices)
            RulesTab(state: state)
                .tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }
                .tag(SettingsTab.rules)
            ActivityTab(state: state)
                .tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
                .tag(SettingsTab.activity)
            AboutTab(state: state)
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsTab.about)
        }
        // Fixed width, like System Settings: zoom and resize only add height.
        .frame(width: 560)
        .frame(minHeight: 540, idealHeight: 540)
        // A menu-bar-only app is never the active app, so its windows stay
        // inactive: grey traffic lights, dimmed title. While Settings is open
        // Steadio acts like a normal app (Dock, ⌘-Tab), then steps back.
        .onAppear {
            state.windowOpened()
            NSApp.activate()
            // SwiftUI's Settings window can only be closed; let it be
            // minimised and zoomed too, like other windows.
            DispatchQueue.main.async {
                let window = NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
                guard let window else { return }
                window.styleMask.formUnion([.miniaturizable, .resizable])
                // Open at the normal size, centred near the top of the
                // screen, rather than wherever it was last zoomed to.
                window.setContentSize(NSSize(width: 560, height: 540))
                window.center()
            }
        }
        .onDisappear { state.windowClosed() }
    }
}

private struct GeneralTab: View {
    @Bindable var state: AppState
    private var loginItem: LoginItem { state.loginItem }

    var body: some View {
        Form {
            Section {
                SettingRow("Switch automatically", icon: "arrow.triangle.2.circlepath",
                           detail: "Use your device rankings whenever something connects, disconnects or the Mac wakes.") {
                    Toggle("", isOn: $state.settings.autoSwitch)
                }
                SettingRow("Open at login", icon: "power",
                           detail: loginItem.canRegister || loginItem.isEnabled
                               ? "Start Steadio when you log in, so your devices stay put from the start."
                               : "Move Steadio to Applications first, then turn this on.") {
                    Toggle("", isOn: Binding(
                        get: { loginItem.isEnabled || loginItem.needsApproval },
                        set: { loginItem.set(enabled: $0) }
                    ))
                    .disabled(!loginItem.canRegister && !loginItem.isEnabled)
                }
                if loginItem.needsApproval {
                    SettingRow("macOS needs your OK", icon: "exclamationmark.shield",
                               detail: "Allow Steadio under Login Items in System Settings.") {
                        Button("Open Login Items…") { loginItem.openSystemSettings() }
                    }
                }
                if let error = loginItem.lastError {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section {
                SettingRow("Notify when switching", icon: "bell.badge",
                           detail: "A notification each time Steadio moves your output or input, with why.") {
                    Toggle("", isOn: Binding(
                        get: { state.settings.notifications },
                        set: { on in
                            state.settings.notifications = on
                            guard on else { return }
                            Task {
                                // Ask macOS the first time; undo if it says no.
                                if await !state.notifier.requestPermission() { state.settings.notifications = false }
                            }
                        }
                    ))
                }
                if state.notifier.permission == .denied {
                    SettingRow("Notifications are off for Steadio", icon: "bell.slash",
                               detail: "Turn them on for Steadio in System Settings → Notifications.") {
                        Button("Open Notifications…") { state.notifier.openSystemSettings() }
                    }
                }
            }

            Section {
                SettingRow("Cycle outputs", icon: "keyboard",
                           detail: "Press it anywhere to move to the next output: your ranked ones first. Steadio keeps it until it disconnects.") {
                    Picker("", selection: $state.settings.cycleShortcut) {
                        ForEach(CycleShortcut.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .fixedSize()
                }
                if state.shortcutTaken {
                    SettingRow("That shortcut is taken", icon: "exclamationmark.triangle",
                               detail: "Another app already uses \(state.settings.cycleShortcut.label). Pick the other one.") {
                        EmptyView()
                    }
                }
                if state.updater.isAvailable {
                    SettingRow("Check for updates", icon: "arrow.down.circle",
                               detail: "Once a day Steadio asks GitHub if there's a new version. Nothing about you or your devices is sent.") {
                        Toggle("", isOn: Binding(
                            get: { state.updater.automaticallyChecks },
                            set: { state.updater.automaticallyChecks = $0 }
                        ))
                    }
                }
                SettingRow("Menu bar icon", icon: "menubar.rectangle",
                           detail: "\u{201C}Current output\u{201D} pictures your device; macOS shows its own AirPods icon, so the two can look alike.") {
                    Picker("", selection: $state.settings.menuBarIcon) {
                        Text("Steadio").tag(MenuBarIconStyle.steadio)
                        Text("Current output").tag(MenuBarIconStyle.currentOutput)
                    }
                    .fixedSize()
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { loginItem.refresh() }
        .task { await state.notifier.refresh() }
    }
}

/// A setting with an icon, a title, a line about what it does, and its
/// control on the right.
private struct SettingRow<Control: View>: View {
    let title: String
    let icon: String
    let detail: String
    @ViewBuilder let control: Control

    init(_ title: String, icon: String, detail: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The control speaks for the row: its name and what it does.
            .accessibilityHidden(true)
            Spacer(minLength: 16)
            control
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(title)
                .accessibilityHint(detail)
        }
        .padding(.vertical, 4)
    }
}

/// Why the AirPods mic is best left off (S-42).
private struct CallQualityNote: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "airpods.pro")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Why keep the AirPods mic off?")
                Text("While their mic is in use, AirPods and other Bluetooth headphones switch to call mode and the sound drops to low quality. With your Mac's mic, they keep playing in full quality.")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Rank devices per role (S-33). Steadio uses the highest-ranked one
/// that's connected; unranked devices are never chosen automatically.
private struct DevicesTab: View {
    @Bindable var state: AppState
    private var role: DefaultRole { state.devicesRole }

    var body: some View {
        let ranked = state.settings.ranked(role, connected: state.menu.devices)
        let ignored = state.settings.ignoredRows(role, connected: state.menu.devices)
        let available = state.menu.hardware(for: role).filter {
            !state.settings.priorities[role].contains($0.uid) && !state.settings.ignored[role].contains($0.uid)
        }

        Form {
            Section {
                Picker("Devices for", selection: $state.devicesRole) {
                    Text("Output").tag(DefaultRole.output)
                    Text("Input").tag(DefaultRole.input)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(role == .input
                     ? "Steadio uses the highest-ranked mic that's connected. Put your Mac's mic first to keep it when AirPods connect."
                     : "Steadio switches to the highest-ranked device that's connected.")
                    .foregroundStyle(.secondary)
            }

            if role == .input {
                Section {
                    CallQualityNote()
                }
            }

            Section("Priority") {
                if ranked.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 30)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing ranked")
                            Text("Steadio leaves this to macOS. The current device stays until something connects or you switch.")
                                .fixedSize(horizontal: false, vertical: true)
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
                                state.settings.rank(device, for: role)
                                state.applyPriorities()
                            }
                            .modernButtonStyle()
                            Menu {
                                neverUse(device)
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .menuStyle(.button)
                            .buttonStyle(.borderless)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("More for \(device.name)")
                        }
                        .contextMenu { neverUse(device) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(device.name)
                        .accessibilityValue(state.menu.isCurrent(device, for: role) ? "In use, not ranked" : "Connected, not ranked")
                        .accessibilityActions {
                            Button("Add to ranking") {
                                state.settings.rank(device, for: role)
                                state.applyPriorities()
                            }
                            neverUse(device)
                        }
                    }
                }
            }

            if !ignored.isEmpty {
                Section {
                    ForEach(ignored) { row in
                        HStack(spacing: 12) {
                            Image(systemName: "nosign")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .frame(width: 30)
                            DeviceText(name: row.name, status: state.menu.defaults[role] == row.uid ? .inUse
                                       : row.isConnected ? .connected : .offline)
                            Spacer()
                            Button("Allow") {
                                state.settings.allow(row.uid, for: role)
                            }
                            .modernButtonStyle()
                            .help("Let Steadio use \(row.name) again")
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.name)
                        .accessibilityValue("Never used automatically")
                        .accessibilityActions {
                            Button("Allow") { state.settings.allow(row.uid, for: role) }
                        }
                    }
                } header: {
                    Text("Never Used")
                } footer: {
                    Text("Steadio never picks these, and moves off them if macOS does. You can still choose one by hand.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .animation(.default, value: state.settings.priorities)
        .animation(.default, value: state.settings.ignored)
    }

    private func neverUse(_ device: AudioDevice) -> some View {
        Button("Never Use Automatically", systemImage: "nosign") {
            state.settings.ignore(device, for: role)
            state.applyPriorities()
        }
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
                Button(action: remove) {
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
        .contextMenu {
            Button("Never Use Automatically", systemImage: "nosign") { ignore(device) }
        }
        // One element for VoiceOver; the small buttons become actions.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(index + 1), \(row.name)")
        .accessibilityValue(status.label)
        .accessibilityActions {
            if index > 0 { Button("Move up") { moveBy(-1) } }
            if index < count - 1 { Button("Move down") { moveBy(1) } }
            Button("Remove from ranking", action: remove)
            Button("Never use automatically") { ignore(device) }
        }
    }

    private func moveBy(_ offset: Int) {
        // onMove semantics: dropping "before" index + 2 moves down one.
        let destination = offset < 0 ? index - 1 : index + 2
        state.settings.priorities.move(role, fromOffsets: IndexSet(integer: index), toOffset: destination)
        state.applyPriorities()
    }

    private func remove() {
        state.settings.priorities.remove(row.uid, from: role)
        state.applyPriorities()
    }

    private func ignore(_ device: AudioDevice) {
        state.settings.ignore(device, for: role)
        state.applyPriorities()
    }

    private func move(_ symbol: String, by offset: Int, disabled: Bool, help: String) -> some View {
        Button {
            moveBy(offset)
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

private struct AboutTab: View {
    let state: AppState
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Steadio").font(.title.bold())
            Text("Version \(Steadio.version)").foregroundStyle(.secondary)
            Text("Keeps your audio devices where you want them.")
            Link("github.com/mohamedzeina/Steadio", destination: URL(string: "https://github.com/mohamedzeina/Steadio")!)
            if state.updater.isAvailable {
                Button("Check for Updates…") { state.updater.checkNow() }
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
