import AppKit
import SteadioCore
import SwiftUI

/// The first-run setup window (S-62): pick the mic to keep and where
/// sound goes first, in under a minute.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var state: AppState?

    func show(state: AppState) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        self.state = state
        let host = NSHostingController(rootView: WelcomeView(state: state) { [weak self] in self?.close() })
        // A fixed size; the window doesn't follow SwiftUI's sizes, so the
        // two can't loop on layout.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Steadio"
        window.setContentSize(NSSize(width: 480, height: 540))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window

        state.windowOpened()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        // Closing it is skipping it: don't ask again at every launch.
        if state?.settings.setUpDone == false { state?.settings.setUpDone = true }
        state?.windowClosed()
    }
}

private struct WelcomeView: View {
    let state: AppState
    let finish: () -> Void

    private enum Step: Int, CaseIterable { case welcome, mic, output, done }
    @State private var step = Step.welcome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil: let macOS decide. Set from the suggestions when the step opens.
    @State private var mic: String?
    @State private var output: String?
    @State private var suggested = false

    private var inputs: [AudioDevice] { state.menu.hardware(for: .input) }
    private var outputs: [AudioDevice] { state.menu.hardware(for: .output) }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .mic: micStep
                case .output: outputStep
                case .done: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 32)
            .padding(.top, 40)

            footer
        }
        .frame(width: 480, height: 540)
        .onAppear(perform: suggest)
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Welcome to Steadio")
                .font(.largeTitle.bold())
            Text("Steadio keeps your sound and your mic where you want them, even when AirPods connect.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                point("mic.fill", "Keeps your Mac's mic, so AirPods stay at full sound quality.")
                point("arrow.up.arrow.down", "Plays sound on your favourite device that's connected.")
                point("menubar.rectangle", "Lives in the menu bar, out of your way.")
            }
            .padding(.top, 12)
        }
    }

    private var micStep: some View {
        stepLayout(
            title: "Which mic should Steadio keep?",
            detail: "When AirPods connect, macOS moves your mic to them, and their sound drops to call quality. Steadio moves it back to the mic you pick here."
        ) {
            choices(inputs, role: .input, selection: $mic,
                    suggestion: Onboarding.suggestedMic(in: inputs)?.uid,
                    none: "Let macOS decide")
        }
    }

    private var outputStep: some View {
        stepLayout(
            title: "Where should sound play first?",
            detail: outputDetail
        ) {
            choices(outputs, role: .output, selection: $output,
                    suggestion: Onboarding.suggestedOutput(in: outputs)?.uid,
                    none: "Let macOS decide")
            if !outputs.contains(where: { $0.transport.isBluetooth }) {
                Label("Connect your AirPods now to include them.", systemImage: "airpods")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
    }

    private var outputDetail: String {
        guard let output, let device = outputs.first(where: { $0.uid == output }) else {
            return "macOS keeps choosing where sound plays. You can rank devices in Settings later."
        }
        if device.transport == .builtIn {
            return "Sound stays on \(device.name), even when headphones connect. Rank them in Settings to use them."
        }
        guard let speakers = outputs.first(where: { $0.transport == .builtIn }) else {
            return "Steadio switches to \(device.name) whenever it's connected."
        }
        return "Steadio switches to \(device.name) whenever it's connected, and to \(speakers.name) when it isn't."
    }

    private var done: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("You're set")
                .font(.largeTitle.bold())
            Text(mic == nil && output == nil
                 ? "Steadio leaves your devices to macOS for now. Click its knob in the menu bar whenever you want to rank some."
                 : "Steadio lives in the menu bar. Click its knob to see what's in use and why, or to change your devices in Settings.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(
                get: { state.loginItem.isEnabled || state.loginItem.needsApproval },
                set: { state.loginItem.set(enabled: $0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Open at login")
                    Text(state.loginItem.canRegister
                         ? "So your devices stay put from the start."
                         : "Move Steadio to Applications first, then turn this on in Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!state.loginItem.canRegister && !state.loginItem.isEnabled)
            .toggleStyle(.switch)
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.top, 12)
        }
    }

    // MARK: Pieces

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stepLayout<Content: View>(title: String, detail: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title.bold())
            Text(detail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 6) { content() }
                    .padding(.vertical, 8)
            }
        }
    }

    private func choices(_ devices: [AudioDevice], role: DefaultRole, selection: Binding<String?>,
                         suggestion: String?, none: String) -> some View {
        VStack(spacing: 6) {
            ForEach(devices) { device in
                choice(selected: selection.wrappedValue == device.uid,
                       badge: device.uid == suggestion ? "Suggested" : nil,
                       action: { selection.wrappedValue = device.uid }) {
                    DeviceTile(device: device, role: role, size: 30)
                    Text(device.name).lineLimit(1)
                }
            }
            choice(selected: selection.wrappedValue == nil, badge: nil, action: { selection.wrappedValue = nil }) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                Text(none).foregroundStyle(.secondary)
            }
        }
    }

    private func choice<Label: View>(selected: Bool, badge: String?, action: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                label()
                if let badge {
                    Text(badge)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
            }
            .padding(10)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? AnyShapeStyle(.tint.opacity(0.1)) : AnyShapeStyle(.quaternary.opacity(0.5)))
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var footer: some View {
        HStack {
            if step == .welcome {
                Button("Skip") { skip() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            } else if step != .done {
                Button("Back") { go(-1) }
            }
            Spacer()
            Button(step == .welcome ? "Get Started" : step == .done ? "Done" : "Continue") {
                if step == .done { complete() } else { go(1) }
            }
            .keyboardShortcut(.defaultAction)
            .prominentButtonStyle()
        }
        // The dots sit on top so they stay centred whatever the buttons say.
        .overlay {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { s in
                    Circle()
                        .fill(s == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
        }
        .controlSize(.large)
        .padding(20)
    }

    // MARK: Actions

    private func suggest() {
        guard !suggested else { return }
        suggested = true
        mic = Onboarding.suggestedMic(in: inputs)?.uid
        output = Onboarding.suggestedOutput(in: outputs)?.uid
    }

    private func go(_ delta: Int) {
        if let next = Step(rawValue: step.rawValue + delta) {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { step = next }
        }
    }

    /// Save the choices and start keeping devices in place.
    private func complete() {
        let devices = state.menu.devices
        state.settings = Onboarding.apply(
            mic: devices.first { $0.uid == mic },
            output: devices.first { $0.uid == output },
            devices: devices,
            to: state.settings
        )
        state.applyPriorities()
        finish()
    }

    private func skip() {
        state.settings.setUpDone = true
        finish()
    }
}
