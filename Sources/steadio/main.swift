import Foundation
import SteadioCore

let usage = """
    steadio \(Steadio.version): inspect and control macOS audio devices

    Usage:
      steadio list [--json]    Show connected audio devices; * marks the defaults
      steadio defaults         Show the current output, input and alert devices
      steadio set <role> <device>
                               Make a device the default. <role> is output, input
                               or alerts; <device> is a name, part of one, or a UID
      steadio watch            Print devices connecting and defaults changing,
                               live, until Ctrl-C
      steadio help             Show this help
    """

let audio = CoreAudioSystem()
var arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.isEmpty ? "help" : arguments.removeFirst()

do {
    switch command {
    case "list":
        guard arguments.isEmpty || arguments == ["--json"] else { fail("usage: steadio list [--json]") }
        try list(json: arguments == ["--json"])
    case "defaults":
        try showDefaults()
    case "set":
        try set(arguments)
    case "watch":
        try await watch()
    case "help", "-h", "--help":
        print(usage)
    default:
        fail("unknown command '\(command)'\n\n\(usage)")
    }
} catch {
    fail("\(error)")
}

func list(json: Bool) throws {
    let devices = try audio.devices()
    if json {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(devices), as: UTF8.self))
        return
    }

    let current = try audio.defaults()
    let hardware = devices.filter { !$0.transport.isVirtual }
    let virtual = devices.filter { $0.transport.isVirtual }
    printSection("Outputs", hardware.filter { $0.supports(.output) }, channels: \.outputChannels) {
        roles($0, current, among: [.output, .systemOutput])
    }
    printSection("Inputs", hardware.filter { $0.supports(.input) }, channels: \.inputChannels) {
        roles($0, current, among: [.input])
    }
    if !virtual.isEmpty {
        printSection("Virtual devices (apps and aggregates)", virtual, channels: { max($0.inputChannels, $0.outputChannels) }) {
            roles($0, current, among: DefaultRole.allCases)
        }
    }
}

func showDefaults() throws {
    let devices = try audio.devices()
    let current = try audio.defaults()
    for role in DefaultRole.allCases {
        let label = "\(role.label):".padding(toLength: 8, withPad: " ", startingAt: 0)
        let uid = current[role]
        let name = uid.flatMap { uid in devices.first { $0.uid == uid }?.name } ?? uid ?? "(none)"
        print("\(label) \(name)")
    }
}

func set(_ arguments: [String]) throws {
    if let first = arguments.first, DefaultRole(label: first) == nil {
        fail("'\(first)' isn't a role; use output, input or alerts")
    }
    guard arguments.count >= 2, let role = DefaultRole(label: arguments[0]) else {
        fail("usage: steadio set <output|input|alerts> <device>")
    }
    let query = arguments.dropFirst().joined(separator: " ")
    switch findDevice(query, in: try audio.devices(), for: role) {
    case let .success(device):
        if try audio.defaults()[role] == device.uid {
            print("\(device.name) is already the \(role.label) device")
            return
        }
        try audio.setDefault(role, to: device.uid)
        print("\(role.label): \(device.name)")
    case let .failure(error):
        // "set output <a mic>": point to the role the device can fill.
        if case .noMatch = error,
           let other = DefaultRole.allCases.first(where: { $0.direction != role.direction }),
           case let .success(device) = findDevice(query, in: try audio.devices(), for: other) {
            fail("\(device.name) is an \(other.direction.rawValue) device. Did you mean: steadio set \(other.label) \"\(device.name)\"")
        }
        fail("\(error)")
    }
}

func watch() async throws {
    var devices = try audio.devices()
    var current = try audio.defaults()
    // Every name seen this session, so a device that just disconnected
    // still shows by name in the default change that follows.
    var names = Dictionary(devices.map { ($0.uid, $0.name) }, uniquingKeysWith: { first, _ in first })
    func name(_ uid: String?) -> String { uid.map { names[$0] ?? $0 } ?? "(none)" }

    print("Watching audio devices. Press Ctrl-C to stop.")
    print("output: \(name(current.output)) · input: \(name(current.input)) · alerts: \(name(current.systemOutput))\n")
    fflush(stdout) // show the header now, even when piped

    for await event in audio.events() {
        // Milliseconds, to measure how soon macOS switches after a device
        // appears (S-34 tunes AutoSwitcher's settle time from this).
        let time = Date().formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits).secondFraction(.fractional(3)))
        switch event {
        case let .devicesChanged(new):
            let oldUIDs = Set(devices.map(\.uid))
            let newUIDs = Set(new.map(\.uid))
            for device in new where !oldUIDs.contains(device.uid) {
                print("\(time)  + connected     \(device.name) (\(device.transport.label), \(directions(device)))")
            }
            for device in devices where !newUIDs.contains(device.uid) {
                print("\(time)  - disconnected  \(device.name) (\(device.transport.label), \(directions(device)))")
            }
            devices = new
            for device in new { names[device.uid] = device.name }
        case let .defaultsChanged(new):
            for role in DefaultRole.allCases where new[role] != current[role] {
                print("\(time)  ~ \(role.label.padding(toLength: 12, withPad: " ", startingAt: 0))\(name(current[role])) → \(name(new[role]))")
            }
            current = new
        }
        fflush(stdout)
    }
}

func directions(_ device: AudioDevice) -> String {
    Direction.allCases.filter { device.supports($0) }.map(\.rawValue).joined(separator: " + ")
}

/// Which of `among` the device is currently the default for, e.g. "output, alerts".
func roles(_ device: AudioDevice, _ current: DefaultDevices, among: [DefaultRole]) -> String {
    among.filter { current[$0] == device.uid }.map(\.label).joined(separator: ", ")
}

func printSection(
    _ title: String,
    _ devices: [AudioDevice],
    channels: (AudioDevice) -> Int,
    defaultFor: (AudioDevice) -> String
) {
    print("\(title):")
    if devices.isEmpty { print("  (none)") }
    let nameWidth = min(36, devices.map(\.name.count).max() ?? 0)
    for device in devices {
        let isDefault = defaultFor(device)
        let mark = isDefault.isEmpty ? " " : "*"
        let name = device.name.padding(toLength: max(nameWidth, device.name.count), withPad: " ", startingAt: 0)
        let transport = device.transport.label.padding(toLength: 14, withPad: " ", startingAt: 0)
        let note = isDefault.isEmpty ? "" : "  (default \(isDefault))"
        print("\(mark) \(name)  \(transport)  \(channels(device)) ch   \(device.uid)\(note)")
    }
    print("")
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("steadio: \(message)\n".utf8))
    exit(1)
}

extension Transport {
    var label: String {
        switch self {
        case .builtIn: "built-in"
        case .usb: "USB"
        case .bluetooth: "Bluetooth"
        case .bluetoothLE: "Bluetooth LE"
        case .hdmi: "HDMI"
        case .displayPort: "DisplayPort"
        case .airPlay: "AirPlay"
        case .thunderbolt: "Thunderbolt"
        case .pci: "PCI"
        case .fireWire: "FireWire"
        case .continuityCamera: "iPhone"
        case .virtual: "virtual"
        case .aggregate: "aggregate"
        case .unknown: "unknown"
        }
    }
}

extension DefaultRole {
    init?(label: String) {
        guard let role = Self.allCases.first(where: { $0.label == label.lowercased() }) else { return nil }
        self = role
    }

    var label: String {
        switch self {
        case .output: "output"
        case .input: "input"
        case .systemOutput: "alerts"
        }
    }
}
