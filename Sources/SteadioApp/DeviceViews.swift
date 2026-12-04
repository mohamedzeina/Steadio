import AppKit
import SteadioCore
import SwiftUI

/// The device's picture on a coloured tile, like System Settings rows.
struct DeviceTile: View {
    let device: AudioDevice
    let role: DefaultRole
    var size: CGFloat = 28
    /// Circles in the menu bar panel (like the Sound menu), rounded
    /// squares in Settings (like System Settings).
    var circle = false

    var body: some View {
        Image(systemName: symbol(for: device, role: role))
            .font(.system(size: size / 2, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: circle
                ? AnyShape(Circle())
                : AnyShape(RoundedRectangle(cornerRadius: size / 4, style: .continuous)))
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

struct DeviceText: View {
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

extension View {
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
func symbol(for device: AudioDevice?, role: DefaultRole) -> String {
    guard role == .output else { return device?.transport == .continuityCamera ? "iphone" : "mic.fill" }
    return symbolNames(forOutput: device).first {
        NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil
    } ?? "speaker.wave.2"
}

