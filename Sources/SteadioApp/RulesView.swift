import AppKit
import SteadioCore
import SwiftUI

/// Settings → Rules (S-53): "when Zoom is running, use the headset".
struct RulesTab: View {
    @Bindable var state: AppState
    @State private var editing: Rule?
    /// The rule waiting for "Delete" to be confirmed.
    @State private var deleting: Rule?
    @State private var confirmsDelete = false

    private var rules: [Rule] { state.settings.rules }

    var body: some View {
        Form {
            Section {
                if rules.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 30)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No rules yet")
                            Text("For example: when Zoom is running, use your headset; when your desk display is connected, use its speakers.")
                                .fixedSize(horizontal: false, vertical: true)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                    RuleRow(rule: rule, devicesSummary: devicesSummary(rule, names: state), index: index, count: rules.count,
                            state: state, delete: { deleting = rule; confirmsDelete = true }) { editing = rule }
                }
                .onMove { source, destination in
                    state.settings.rules.move(fromOffsets: source, toOffset: destination)
                }
            } header: {
                Text("Rules")
            } footer: {
                Text("Rules come before your ranking. For output and input, the first rule that applies wins. A device you pick by hand still wins until it disconnects.")
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Add Rule…", systemImage: "plus") {
                        editing = Rule(condition: .appRunning(bundleID: "", name: ""))
                    }
                    .modernButtonStyle()
                }
            }
        }
        .formStyle(.grouped)
        .animation(.default, value: rules)
        .confirmationDialog("Delete this rule?", isPresented: $confirmsDelete, presenting: deleting) { rule in
            Button("Delete Rule", role: .destructive) {
                state.settings.rules.removeAll { $0.id == rule.id }
            }
        } message: { rule in
            Text("Steadio stops following \"When \(rule.condition.summary)\".")
        }
        .sheet(item: $editing) { rule in
            RuleEditor(state: state, rule: rule) { saved in
                if let index = state.settings.rules.firstIndex(where: { $0.id == saved.id }) {
                    state.settings.rules[index] = saved
                } else {
                    state.settings.rules.append(saved)
                }
                editing = nil
            } cancel: {
                editing = nil
            }
        }
    }
}

/// What a rule switches to, by name ("Output: AirPods · Input: MacBook
/// Pro Microphone"). Worked out by the list, so a row redraws only when
/// its own text changes, not whenever any device does (S-66).
@MainActor
private func devicesSummary(_ rule: Rule, names state: AppState) -> String {
    let parts = [DefaultRole.output, .input].compactMap { role -> String? in
        guard let uid = rule[role] else { return nil }
        return "\(role == .input ? "Input" : "Output"): \(state.name(of: uid))"
    }
    return parts.isEmpty ? "Changes nothing yet" : parts.joined(separator: " · ")
}

private struct RuleRow: View {
    let rule: Rule
    let devicesSummary: String
    let index: Int
    let count: Int
    @Bindable var state: AppState
    let delete: () -> Void
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ConditionIcon(condition: rule.condition)
            Button(action: edit) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("When \(rule.condition.summary)")
                        .lineLimit(1)
                        .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                    Text(devicesSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Edit this rule")

            HStack(spacing: 2) {
                arrow("chevron.up", to: index - 1, disabled: index == 0, help: "Check earlier")
                arrow("chevron.down", to: index + 1, disabled: index == count - 1, help: "Check later")
                Button(action: delete) {
                    Image(systemName: "minus.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help("Delete this rule")
            }
            .foregroundStyle(.secondary)

            Toggle("Enabled", isOn: $state.settings[ruleEnabled: rule.id])
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Edit…", action: edit)
            Button("Delete…", role: .destructive, action: delete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rule \(index + 1): when \(rule.condition.summary)")
        .accessibilityValue("\(devicesSummary). \(rule.isEnabled ? "On" : "Off")")
        .accessibilityActions {
            Button("Edit", action: edit)
            Button(rule.isEnabled ? "Turn off" : "Turn on") { state.settings[ruleEnabled: rule.id].toggle() }
            if index > 0 { Button("Check earlier") { moveTo(index - 1) } }
            if index < count - 1 { Button("Check later") { moveTo(index + 1) } }
            Button("Delete", action: delete)
        }
    }

    /// One change to the rules, so the switcher applies once: removing
    /// then inserting separately could switch devices twice.
    private func moveTo(_ target: Int) {
        var rules = state.settings.rules
        guard let i = rules.firstIndex(where: { $0.id == rule.id }), rules.indices.contains(target) else { return }
        rules.insert(rules.remove(at: i), at: target)
        state.settings.rules = rules
    }

    private func arrow(_ symbol: String, to target: Int, disabled: Bool, help: String) -> some View {
        Button {
            moveTo(target)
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

/// The app's own icon for an app rule, a display for a display rule.
private struct ConditionIcon: View {
    let condition: Rule.Condition

    /// Icons by bundle ID, looked up once rather than at every redraw of a
    /// rule row (S-66). Only found icons are kept, so an app installed
    /// later still gets its icon.
    @MainActor private static var icons: [String: NSImage] = [:]

    @MainActor private static func icon(for bundleID: String) -> NSImage? {
        if let icon = icons[bundleID] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleID] = icon
        return icon
    }

    var body: some View {
        Group {
            switch condition {
            case let .appRunning(bundleID, _):
                if let icon = Self.icon(for: bundleID) {
                    Image(nsImage: icon)
                        .resizable()
                } else {
                    Image(systemName: "app.dashed").font(.title2).foregroundStyle(.secondary)
                }
            case .displayConnected:
                Image(systemName: "display").font(.title3).foregroundStyle(.tint)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}

/// The sheet for adding or editing a rule.
private struct RuleEditor: View {
    let state: AppState
    @State var rule: Rule
    let save: (Rule) -> Void
    let cancel: () -> Void

    private enum Kind: Hashable { case app, display }

    @State private var apps = RuleContextMonitor.runningApps()
    @State private var displays = RuleContextMonitor.externalDisplays()

    private var kind: Kind {
        if case .displayConnected = rule.condition { .display } else { .app }
    }

    private var canSave: Bool {
        let hasCondition = switch rule.condition {
        case let .appRunning(id, _): !id.isEmpty
        case let .displayConnected(id, _): !id.isEmpty
        }
        return hasCondition && (rule.output != nil || rule.input != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("When") {
                    Picker("Condition", selection: Binding(
                        get: { kind },
                        set: { new in
                            guard new != kind else { return }
                            rule.condition = new == .app ? .appRunning(bundleID: "", name: "") : .displayConnected(id: "", name: "")
                        }
                    )) {
                        Text("An app is running").tag(Kind.app)
                        Text("A display is connected").tag(Kind.display)
                    }
                    switch rule.condition {
                    case let .appRunning(bundleID, name): appPicker(bundleID: bundleID, name: name)
                    case let .displayConnected(id, name): displayPicker(id: id, name: name)
                    }
                }
                Section {
                    devicePicker(.output)
                    devicePicker(.input)
                } header: {
                    Text("Use")
                } footer: {
                    Text("“Don't change” leaves that one to other rules and your ranking.")
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    for role in [DefaultRole.output, .input] {
                        if let uid = rule[role], let device = state.menu.devices.first(where: { $0.uid == uid }) {
                            state.settings.noteNames(of: [device])
                        }
                    }
                    save(rule)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding()
        }
        .frame(width: 460, height: 350)
    }

    @ViewBuilder
    private func appPicker(bundleID: String, name: String) -> some View {
        // The chosen app stays listed even when it isn't running.
        let options = apps.contains { $0.bundleID == bundleID } || bundleID.isEmpty
            ? apps : [RuleContextMonitor.App(bundleID: bundleID, name: name)] + apps
        HStack {
            Picker("App", selection: Binding(
                get: { bundleID },
                set: { id in
                    let app = options.first { $0.bundleID == id }
                    rule.condition = .appRunning(bundleID: id, name: app?.name ?? id)
                }
            )) {
                if bundleID.isEmpty { Text("Choose…").tag("") }
                ForEach(options) { app in Text(app.name).tag(app.bundleID) }
            }
            Button("Other…") {
                if let app = RuleContextMonitor.chooseApp() {
                    if !apps.contains(app) { apps.insert(app, at: 0) }
                    rule.condition = .appRunning(bundleID: app.bundleID, name: app.name)
                }
            }
            .help("Pick an app that isn't running")
        }
    }

    @ViewBuilder
    private func displayPicker(id: String, name: String) -> some View {
        let options = displays.contains { $0.id == id } || id.isEmpty
            ? displays : [RuleContextMonitor.Display(id: id, name: name)] + displays
        if options.isEmpty {
            Text("Connect the display first, then choose it here.")
                .foregroundStyle(.secondary)
        } else {
            Picker("Display", selection: Binding(
                get: { id },
                set: { new in
                    rule.condition = .displayConnected(id: new, name: options.first { $0.id == new }?.name ?? new)
                }
            )) {
                if id.isEmpty { Text("Choose…").tag("") }
                ForEach(options) { display in Text(display.name).tag(display.id) }
            }
        }
    }

    private func devicePicker(_ role: DefaultRole) -> some View {
        let connected = state.menu.hardware(for: role)
        let current = rule[role]
        let offline = current.flatMap { uid in connected.contains { $0.uid == uid } ? nil : uid }
        return Picker(role == .input ? "Input" : "Output", selection: $rule[role]) {
            Text("Don't change").tag(String?.none)
            Divider()
            if let offline {
                Text("\(state.name(of: offline)) (not connected)").tag(String?.some(offline))
            }
            ForEach(connected) { device in
                Text(device.name).tag(String?.some(device.uid))
            }
        }
    }
}
