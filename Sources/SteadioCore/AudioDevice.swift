/// Which way audio flows through a device.
public enum Direction: String, Sendable, CaseIterable, Codable {
    case output
    case input
}

/// How a device is connected. Mirrors CoreAudio's transport types, minus
/// the ones that never show up on a Mac.
public enum Transport: String, Sendable, Codable, CaseIterable {
    case builtIn
    case usb
    case bluetooth
    case bluetoothLE
    case hdmi
    case displayPort
    case airPlay
    case thunderbolt
    case pci
    case fireWire
    case continuityCamera
    case virtual
    case aggregate
    case unknown

    /// Devices made by software (Zoom, Teams, BlackHole, Loopback, aggregates)
    /// rather than real hardware. They're listed separately so they don't
    /// clutter priorities.
    public var isVirtual: Bool { self == .virtual || self == .aggregate }

    public var isBluetooth: Bool { self == .bluetooth || self == .bluetoothLE }
}

/// An audio device as Steadio sees it.
///
/// Identified by `uid`: CoreAudio's numeric device IDs change across
/// reboots and reconnects, but the UID stays the same, so it's what
/// settings are keyed by.
public struct AudioDevice: Sendable, Hashable, Identifiable, Codable {
    public let uid: String
    public let name: String
    public let transport: Transport
    public let inputChannels: Int
    public let outputChannels: Int
    /// Roles macOS won't take this device for, though it has channels in
    /// that direction (some virtual and Continuity devices; CoreAudio's
    /// "can be default device" properties).
    public let notDefaultFor: Set<DefaultRole>

    public var id: String { uid }

    public init(uid: String, name: String, transport: Transport, inputChannels: Int, outputChannels: Int,
                notDefaultFor: Set<DefaultRole> = []) {
        self.uid = uid
        self.name = name
        self.transport = transport
        self.inputChannels = inputChannels
        self.outputChannels = outputChannels
        self.notDefaultFor = notDefaultFor
    }

    public func supports(_ direction: Direction) -> Bool {
        switch direction {
        case .output: outputChannels > 0
        case .input: inputChannels > 0
        }
    }

    /// Whether this device can be the default for `role`: it has channels
    /// that way, and macOS allows it.
    public func canBeDefault(_ role: DefaultRole) -> Bool {
        supports(role.direction) && !notDefaultFor.contains(role)
    }
}

/// The three defaults macOS keeps: where sound plays, which mic is used,
/// and where alert sounds play. Values are device UIDs; nil if unset.
public struct DefaultDevices: Sendable, Equatable, Codable {
    public var output: String?
    public var input: String?
    public var systemOutput: String?

    public init(output: String? = nil, input: String? = nil, systemOutput: String? = nil) {
        self.output = output
        self.input = input
        self.systemOutput = systemOutput
    }

    public subscript(role: DefaultRole) -> String? {
        get {
            switch role {
            case .output: output
            case .input: input
            case .systemOutput: systemOutput
            }
        }
        set {
            switch role {
            case .output: output = newValue
            case .input: input = newValue
            case .systemOutput: systemOutput = newValue
            }
        }
    }
}

/// One of the defaults macOS keeps.
public enum DefaultRole: String, Sendable, CaseIterable, Codable {
    case output
    case input
    /// Where alerts and system sounds play.
    case systemOutput

    /// The direction a device needs to fill this role.
    public var direction: Direction {
        self == .input ? .input : .output
    }
}
