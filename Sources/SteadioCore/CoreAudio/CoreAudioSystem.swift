import CoreAudio

/// The real audio system, backed by CoreAudio.
public final class CoreAudioSystem: Sendable {
    public init() {}

    /// All devices currently connected, in CoreAudio's order.
    ///
    /// A device that disappears while it's being read (unplugged mid-call)
    /// is skipped rather than failing the whole list.
    public func devices() throws -> [AudioDevice] {
        try deviceIDs().compactMap { try? device(id: $0) }
    }

    /// The current default output, input and alert-sound devices.
    public func defaults() throws -> DefaultDevices {
        var result = DefaultDevices()
        for role in DefaultRole.allCases {
            result[role] = try defaultUID(role)
        }
        return result
    }

    private func defaultUID(_ role: DefaultRole) throws -> String? {
        let id = try readValue(
            systemObject, role.selector, initial: AudioObjectID(kAudioObjectUnknown),
            operation: "read the default \(role.label.lowercased()) device"
        )
        guard id != kAudioObjectUnknown else { return nil }
        return try readString(id, kAudioDevicePropertyDeviceUID, operation: "read the default device's UID")
    }

    /// Make the device with `uid` the default for `role`.
    public func setDefault(_ role: DefaultRole, to uid: String) throws {
        guard let (id, device) = try deviceIDs().lazy
            .compactMap({ id in (try? self.device(id: id)).map { (id, $0) } })
            .first(where: { $0.1.uid == uid })
        else {
            throw AudioSystemError.deviceNotFound(uid)
        }
        guard device.canBeDefault(role) else {
            throw AudioSystemError.unsupported(device: device.name, role: role)
        }

        var address = propertyAddress(role.selector)
        var value = id
        try check(
            AudioObjectSetPropertyData(systemObject, &address, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &value),
            "set the default \(role.label.lowercased()) device"
        )
    }

    /// The CoreAudio object IDs of the devices now, for listening to them;
    /// empty if they can't be read.
    func deviceObjectIDs() -> [AudioObjectID] {
        (try? deviceIDs()) ?? []
    }

    private func deviceIDs() throws -> [AudioObjectID] {
        try readObjectIDs(systemObject, kAudioHardwarePropertyDevices, operation: "list audio devices")
    }

    func device(id: AudioObjectID) throws -> AudioDevice {
        let uid = try readString(id, kAudioDevicePropertyDeviceUID, operation: "read a device's UID")
        let name = (try? readString(id, kAudioObjectPropertyName, operation: "read a device's name")) ?? uid
        let transportCode = (try? readValue(
            id, kAudioDevicePropertyTransportType, initial: UInt32(0), operation: "read a device's transport type"
        )) ?? 0
        // Unreadable means allowed: only a clear "no" keeps a device out.
        func allowed(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> Bool {
            ((try? readValue(id, selector, scope: scope, initial: UInt32(1), operation: "read whether a device can be a default")) ?? 1) != 0
        }
        var notDefaultFor: Set<DefaultRole> = []
        if !allowed(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput) { notDefaultFor.insert(.output) }
        if !allowed(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeInput) { notDefaultFor.insert(.input) }
        if !allowed(kAudioDevicePropertyDeviceCanBeDefaultSystemDevice, kAudioObjectPropertyScopeOutput) { notDefaultFor.insert(.systemOutput) }
        return AudioDevice(
            uid: uid,
            name: name,
            transport: Transport(coreAudio: transportCode),
            inputChannels: channelCount(id, scope: kAudioObjectPropertyScopeInput),
            outputChannels: channelCount(id, scope: kAudioObjectPropertyScopeOutput),
            notDefaultFor: notDefaultFor
        )
    }
}

extension Transport {
    init(coreAudio code: UInt32) {
        let known: [UInt32: Transport] = [
            kAudioDeviceTransportTypeBuiltIn: .builtIn,
            kAudioDeviceTransportTypeUSB: .usb,
            kAudioDeviceTransportTypeBluetooth: .bluetooth,
            kAudioDeviceTransportTypeBluetoothLE: .bluetoothLE,
            kAudioDeviceTransportTypeHDMI: .hdmi,
            kAudioDeviceTransportTypeDisplayPort: .displayPort,
            kAudioDeviceTransportTypeAirPlay: .airPlay,
            kAudioDeviceTransportTypeThunderbolt: .thunderbolt,
            kAudioDeviceTransportTypePCI: .pci,
            kAudioDeviceTransportTypeFireWire: .fireWire,
            kAudioDeviceTransportTypeContinuityCaptureWired: .continuityCamera,
            kAudioDeviceTransportTypeContinuityCaptureWireless: .continuityCamera,
            kAudioDeviceTransportTypeVirtual: .virtual,
            kAudioDeviceTransportTypeAggregate: .aggregate,
            kAudioDeviceTransportTypeAutoAggregate: .aggregate,
        ]
        self = known[code] ?? .unknown
    }
}

extension DefaultRole {
    /// The system-object property that holds this default.
    var selector: AudioObjectPropertySelector {
        switch self {
        case .output: kAudioHardwarePropertyDefaultOutputDevice
        case .input: kAudioHardwarePropertyDefaultInputDevice
        case .systemOutput: kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
}
