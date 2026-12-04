import Foundation
import SteadioCore

let usage = """
    steadio \(Steadio.version): inspect and control macOS audio devices

    Usage:
      steadio list [--json]    Show connected audio devices
      steadio help             Show this help
    """

let audio = CoreAudioSystem()
var arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.isEmpty ? "help" : arguments.removeFirst()

do {
    switch command {
    case "list":
        try list(json: arguments.contains("--json"))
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

    let hardware = devices.filter { !$0.transport.isVirtual }
    let virtual = devices.filter { $0.transport.isVirtual }
    printSection("Outputs", hardware.filter { $0.supports(.output) }, channels: \.outputChannels)
    printSection("Inputs", hardware.filter { $0.supports(.input) }, channels: \.inputChannels)
    if !virtual.isEmpty {
        printSection("Virtual devices (apps and aggregates)", virtual, channels: { max($0.inputChannels, $0.outputChannels) })
    }
}

func printSection(_ title: String, _ devices: [AudioDevice], channels: (AudioDevice) -> Int) {
    print("\(title):")
    if devices.isEmpty { print("  (none)") }
    let nameWidth = min(36, devices.map(\.name.count).max() ?? 0)
    for device in devices {
        let name = device.name.padding(toLength: max(nameWidth, device.name.count), withPad: " ", startingAt: 0)
        let transport = device.transport.label.padding(toLength: 14, withPad: " ", startingAt: 0)
        print("  \(name)  \(transport)  \(channels(device)) ch   \(device.uid)")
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
