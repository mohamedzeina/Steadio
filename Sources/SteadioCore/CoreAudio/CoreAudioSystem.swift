import CoreAudio

/// The real audio system, backed by CoreAudio.
public final class CoreAudioSystem: Sendable {
    public init() {}

    /// All devices currently connected, in CoreAudio's order.
    ///
    /// A device that disappears while it's being read (unplugged mid-call)
    /// is skipped rather than failing the whole list.
    public func devices() throws -> [AudioDevice] {
        try readObjectIDs(systemObject, kAudioHardwarePropertyDevices, operation: "list audio devices")
            .compactMap { try? device(id: $0) }
    }

    func device(id: AudioObjectID) throws -> AudioDevice {
        let uid = try readString(id, kAudioDevicePropertyDeviceUID, operation: "read a device's UID")
        let name = (try? readString(id, kAudioObjectPropertyName, operation: "read a device's name")) ?? uid
        let transportCode = (try? readValue(
            id, kAudioDevicePropertyTransportType, initial: UInt32(0), operation: "read a device's transport type"
        )) ?? 0
        return AudioDevice(
            uid: uid,
            name: name,
            transport: Transport(coreAudio: transportCode),
            inputChannels: channelCount(id, scope: kAudioObjectPropertyScopeInput),
            outputChannels: channelCount(id, scope: kAudioObjectPropertyScopeOutput)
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
