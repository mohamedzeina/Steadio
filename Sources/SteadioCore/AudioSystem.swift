/// Something that changed in the audio system.
public enum AudioSystemEvent: Sendable, Equatable {
    /// A device connected or disconnected. Carries the full new list.
    case devicesChanged([AudioDevice])
    /// One of the defaults changed, by macOS, the user or Steadio.
    case defaultsChanged(DefaultDevices)
}

public enum AudioSystemError: Error, Equatable, CustomStringConvertible {
    /// A CoreAudio call failed. `status` is its OSStatus.
    case coreAudio(operation: String, status: Int32)
    case deviceNotFound(String)
    /// The device can't fill that role, e.g. a mic as the output.
    case unsupported(device: String, role: DefaultRole)

    public var description: String {
        switch self {
        case let .coreAudio(operation, status):
            "CoreAudio error \(status) while trying to \(operation)"
        case let .deviceNotFound(uid):
            "no audio device with UID \(uid)"
        case let .unsupported(device, role):
            "\(device) can't be used as the \(role.label.lowercased()) device"
        }
    }
}

/// The audio system Steadio reads and controls.
///
/// The real implementation talks to CoreAudio; tests use `FakeAudioSystem`.
/// Everything that decides *what* to do works against this protocol, so it
/// can be tested without real hardware.
public protocol AudioSystem: Sendable {
    /// All devices currently connected.
    func devices() throws -> [AudioDevice]

    /// The current defaults.
    func defaults() throws -> DefaultDevices

    /// Make the device with `uid` the default for `role`.
    func setDefault(_ role: DefaultRole, to uid: String) throws

    /// Changes as they happen. Each call returns an independent stream;
    /// it stops listening when the stream is cancelled.
    func events() -> AsyncStream<AudioSystemEvent>
}
