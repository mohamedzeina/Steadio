import Observation

/// What the menu bar shows: connected devices and the current defaults,
/// kept up to date from the audio system's events.
///
/// Works against `AudioSystem`, so it runs the same on CoreAudio and on
/// `FakeAudioSystem` in tests.
@MainActor
@Observable
public final class DeviceMenuModel {
    public private(set) var devices: [AudioDevice] = []
    public private(set) var defaults = DefaultDevices()
    /// The last thing that went wrong, shown in the menu until the next
    /// successful action.
    public private(set) var lastError: String?

    @ObservationIgnored private let audio: any AudioSystem
    @ObservationIgnored private var listening: Task<Void, Never>?

    public init(audio: any AudioSystem) {
        self.audio = audio
    }

    /// Read the current state, then follow changes until `stop()`.
    public func start() {
        guard listening == nil else { return }
        let stream = audio.events()
        refresh()
        listening = Task { [weak self] in
            for await event in stream {
                self?.apply(event)
            }
        }
    }

    public func stop() {
        listening?.cancel()
        listening = nil
    }

    /// Hardware devices that can fill `role`, in CoreAudio's order.
    public func hardware(for role: DefaultRole) -> [AudioDevice] {
        devices.filter { $0.canBeDefault(role) && !$0.transport.isVirtual }
    }

    /// Virtual devices (Zoom, BlackHole, aggregates) that can fill `role`.
    public func virtual(for role: DefaultRole) -> [AudioDevice] {
        devices.filter { $0.canBeDefault(role) && $0.transport.isVirtual }
    }

    /// Every device you can switch `role` to by hand, hardware first: what
    /// the menu lists and what Shortcuts offers (S-65).
    public func choices(for role: DefaultRole) -> [AudioDevice] {
        hardware(for: role) + virtual(for: role)
    }

    /// The connected device with `uid`, if it can fill `role`. Shortcuts
    /// keep a device's UID, so this finds it again in a later run.
    public func device(uid: String, for role: DefaultRole) -> AudioDevice? {
        choices(for: role).first { $0.uid == uid }
    }

    /// The connected device that's currently the default for `role`.
    public func currentDevice(for role: DefaultRole) -> AudioDevice? {
        defaults[role].flatMap { uid in devices.first { $0.uid == uid } }
    }

    public func isCurrent(_ device: AudioDevice, for role: DefaultRole) -> Bool {
        defaults[role] == device.uid
    }

    /// Switch `role` to `device`, as if picked in the Sound menu.
    /// Returns whether the switch worked.
    @discardableResult
    public func select(_ device: AudioDevice, for role: DefaultRole) -> Bool {
        do {
            try audio.setDefault(role, to: device.uid)
            // Don't wait for the event: show the new choice right away.
            defaults[role] = device.uid
            lastError = nil
            return true
        } catch {
            lastError = "Couldn't switch to \(device.name): \(error)"
            return false
        }
    }

    func refresh() {
        do {
            devices = try audio.devices()
            defaults = try audio.defaults()
            lastError = nil
        } catch {
            lastError = "Couldn't read audio devices: \(error)"
        }
    }

    func apply(_ event: AudioSystemEvent) {
        switch event {
        case let .devicesChanged(list): devices = list
        case let .defaultsChanged(new): defaults = new
        }
    }
}
