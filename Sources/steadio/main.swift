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
      steadio help             Show this help
    """

let audio = CoreAudioSystem()
var arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.isEmpty ? "help" : arguments.removeFirst()

do {
    switch command {
    case "list":
        try list(json: arguments.contains("--json"))
    case "defaults":
        try showDefaults()
    case "set":
        try set(arguments)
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
