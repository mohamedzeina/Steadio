import AppIntents
import SteadioCore

// Shortcuts and Spotlight actions (S-65).
//
// Saved shortcuts refer to these types by name and to devices by their
// CoreAudio UID, so renaming a type or changing what an id holds breaks
// them. Add new ones; don't rename these.
//
// Parked (2026-12-09): this branch isn't on main. Shortcuts lists the
// actions, but running one fails with LinkDaemon.ProcessRegistry error 0:
// linkd won't register an app whose signature has no team ID ("Unable to
// get teamId"), and releases are ad-hoc signed (S-70). It needs a
// Developer ID (Apple Developer Program) to work.
//
// SwiftPM doesn't extract App Intents metadata the way Xcode does, so
// scripts/bundle-app.sh runs appintentsmetadataprocessor itself. Without
// that step the app still works, but Shortcuts doesn't see these.

// MARK: Devices

/// A device that can play sound, picked in Shortcuts.
struct OutputDevice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Output Device"
    static let defaultQuery = OutputDeviceQuery()

    /// The CoreAudio UID, which stays the same across reboots.
    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

/// A microphone, picked in Shortcuts.
struct InputDevice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Input Device"
    static let defaultQuery = InputDeviceQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct OutputDeviceQuery: EntityQuery {
    @Dependency private var state: AppState

    // A saved device that isn't connected still resolves, under its saved
    // name, so running the shortcut can say it isn't connected.
    @MainActor
    func entities(for identifiers: [String]) async throws -> [OutputDevice] {
        state.start()
        return identifiers.map { OutputDevice(id: $0, name: state.name(of: $0)) }
    }

    @MainActor
    func suggestedEntities() async throws -> [OutputDevice] {
        state.start()
        return state.menu.choices(for: .output).map { OutputDevice(id: $0.uid, name: $0.name) }
    }
}

struct InputDeviceQuery: EntityQuery {
    @Dependency private var state: AppState

    @MainActor
    func entities(for identifiers: [String]) async throws -> [InputDevice] {
        state.start()
        return identifiers.map { InputDevice(id: $0, name: state.name(of: $0)) }
    }

    @MainActor
    func suggestedEntities() async throws -> [InputDevice] {
        state.start()
        return state.menu.choices(for: .input).map { InputDevice(id: $0.uid, name: $0.name) }
    }
}

// MARK: Actions

struct SwitchOutput: AppIntent {
    static let title: LocalizedStringResource = "Switch Output"
    static let description = IntentDescription(
        "Plays sound on the device you choose. Steadio keeps it there until the device disconnects, like a pick from its menu.")

    @Parameter(title: "Device")
    var device: OutputDevice

    static var parameterSummary: some ParameterSummary {
        Summary("Switch output to \(\.$device)")
    }

    @Dependency private var state: AppState

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let name = try switchDevice(uid: device.id, name: device.name, role: .output, state: state)
        return .result(dialog: "Sound plays on \(name).")
    }
}

struct SwitchInput: AppIntent {
    static let title: LocalizedStringResource = "Switch Input"
    static let description = IntentDescription(
        "Uses the microphone you choose. Steadio keeps it until the device disconnects, like a pick from its menu.")

    @Parameter(title: "Device")
    var device: InputDevice

    static var parameterSummary: some ParameterSummary {
        Summary("Switch input to \(\.$device)")
    }

    @Dependency private var state: AppState

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let name = try switchDevice(uid: device.id, name: device.name, role: .input, state: state)
        return .result(dialog: "The mic is now \(name).")
    }
}

struct NextOutput: AppIntent {
    static let title: LocalizedStringResource = "Switch to Next Output"
    static let description = IntentDescription(
        "Moves sound to the next connected output, in your ranking's order, like the cycle-outputs keyboard shortcut.")

    @Dependency private var state: AppState

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        state.start()
        guard let next = state.cycleOutput(beepIfStuck: false) else { throw SteadioIntentError.noOtherOutput }
        return .result(dialog: "Sound plays on \(next.name).")
    }
}

struct PauseSteadio: AppIntent {
    static let title: LocalizedStringResource = "Pause Steadio"
    static let description = IntentDescription(
        "Stops Steadio switching devices for a while, so macOS chooses. It starts again by itself.")

    @Parameter(title: "Minutes", default: 60, inclusiveRange: (1, 1440))
    var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Pause Steadio for \(\.$minutes) minutes")
    }

    @Dependency private var state: AppState

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        state.start()
        state.pause(for: .seconds(minutes * 60))
        return .result(dialog: "Steadio is paused for \(minutes) minutes.")
    }
}

struct ResumeSteadio: AppIntent {
    static let title: LocalizedStringResource = "Resume Steadio"
    static let description = IntentDescription(
        "Ends a pause, and puts your devices back in line straight away.")

    @Dependency private var state: AppState

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        state.start()
        state.resume()
        return .result(dialog: "Steadio is switching devices again.")
    }
}

/// Switch `role` to the device with `uid`, as your pick. Returns its name.
@MainActor
private func switchDevice(uid: String, name: String, role: DefaultRole, state: AppState) throws -> String {
    state.start()
    guard let device = state.menu.device(uid: uid, for: role) else {
        throw SteadioIntentError.notConnected(name)
    }
    guard state.pick(device, for: role) else {
        throw SteadioIntentError.switchFailed(device.name)
    }
    return device.name
}

enum SteadioIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notConnected(String)
    case switchFailed(String)
    case noOtherOutput

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notConnected(let name): "\(name) isn't connected."
        case .switchFailed(let name): "macOS didn't switch to \(name)."
        case .noOtherOutput: "There's no other output to switch to."
        }
    }
}

// MARK: Spotlight and Siri

/// Ready-made shortcuts: they show up in Spotlight and the Shortcuts app
/// without setting anything up. Every phrase names the app, or macOS
/// drops it.
struct SteadioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SwitchOutput(),
                    phrases: ["Switch \(.applicationName) output", "Change output with \(.applicationName)"],
                    shortTitle: "Switch Output", systemImageName: "speaker.wave.2")
        AppShortcut(intent: SwitchInput(),
                    phrases: ["Switch \(.applicationName) input", "Change mic with \(.applicationName)"],
                    shortTitle: "Switch Input", systemImageName: "mic")
        AppShortcut(intent: NextOutput(),
                    phrases: ["Next output in \(.applicationName)", "Cycle outputs with \(.applicationName)"],
                    shortTitle: "Next Output", systemImageName: "arrow.forward.circle")
        AppShortcut(intent: PauseSteadio(),
                    phrases: ["Pause \(.applicationName)"],
                    shortTitle: "Pause Steadio", systemImageName: "pause.circle")
        AppShortcut(intent: ResumeSteadio(),
                    phrases: ["Resume \(.applicationName)"],
                    shortTitle: "Resume Steadio", systemImageName: "play.circle")
    }
}
