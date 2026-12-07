import CoreAudio
import Dispatch

extension CoreAudioSystem: AudioSystem {
    /// Changes to the device list and the defaults, as they happen.
    ///
    /// Built on CoreAudio property listeners on the system object. CoreAudio
    /// often fires several callbacks for one change (output and alert
    /// devices switching together, a device list settling after a
    /// Bluetooth connect), so an event is only yielded when the value
    /// actually differs from the last one. Cancelling the stream removes
    /// the listeners.
    public func events() -> AsyncStream<AudioSystemEvent> {
        AsyncStream { continuation in
            let listeners = Listeners(system: self, continuation: continuation)
            listeners.start()
            continuation.onTermination = { _ in listeners.stop() }
        }
    }
}

/// The listener blocks for one event stream. All callbacks run on one
/// serial queue, which is also the only place `lastDevices` and
/// `lastDefaults` are touched.
private final class Listeners: @unchecked Sendable {
    private let system: CoreAudioSystem
    private let continuation: AsyncStream<AudioSystemEvent>.Continuation
    private let queue = DispatchQueue(label: "app.steadio.coreaudio-events")
    private var registered: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    /// Per device: listeners on its stream layout, so a device whose
    /// channels change after it appears (some Bluetooth and USB devices
    /// get their streams late) is seen again.
    private var perDevice: [AudioObjectID: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)]] = [:]
    private var lastDevices: [AudioDevice]?
    private var lastDefaults: DefaultDevices?

    init(system: CoreAudioSystem, continuation: AsyncStream<AudioSystemEvent>.Continuation) {
        self.system = system
        self.continuation = continuation
    }

    func start() {
        queue.sync {
            lastDevices = try? system.devices()
            lastDefaults = try? system.defaults()
            listen(to: kAudioHardwarePropertyDevices) { $0.devicesMayHaveChanged() }
            followDevices()
            for role in DefaultRole.allCases {
                listen(to: role.selector) { $0.defaultsMayHaveChanged() }
            }
        }
    }

    func stop() {
        queue.sync {
            for (address, block) in registered {
                var address = address
                AudioObjectRemovePropertyListenerBlock(systemObject, &address, queue, block)
            }
            registered.removeAll()
            for id in Array(perDevice.keys) { unfollow(id) }
        }
    }

    private func listen(to selector: AudioObjectPropertySelector, _ handler: @escaping (Listeners) -> Void) {
        var address = propertyAddress(selector)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            if let self { handler(self) }
        }
        if AudioObjectAddPropertyListenerBlock(systemObject, &address, queue, block) == noErr {
            registered.append((address, block))
        }
    }

    /// Listen to the stream layout of devices that appeared, and stop for
    /// ones that went away. Runs on `queue`.
    private func followDevices() {
        let ids = Set(system.deviceObjectIDs())
        for id in perDevice.keys where !ids.contains(id) { unfollow(id) }
        for id in ids where perDevice[id] == nil {
            var blocks: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
            for scope in [kAudioObjectPropertyScopeInput, kAudioObjectPropertyScopeOutput] {
                var address = propertyAddress(kAudioDevicePropertyStreamConfiguration, scope: scope)
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.devicesMayHaveChanged() }
                if AudioObjectAddPropertyListenerBlock(id, &address, queue, block) == noErr {
                    blocks.append((address, block))
                }
            }
            perDevice[id] = blocks
        }
    }

    private func unfollow(_ id: AudioObjectID) {
        for (address, block) in perDevice.removeValue(forKey: id) ?? [] {
            var address = address
            // Fails harmlessly for a device that's already gone.
            AudioObjectRemovePropertyListenerBlock(id, &address, queue, block)
        }
    }

    private func devicesMayHaveChanged() {
        followDevices()
        guard let devices = try? system.devices(), devices != lastDevices else { return }
        lastDevices = devices
        continuation.yield(.devicesChanged(devices))
    }

    private func defaultsMayHaveChanged() {
        guard let defaults = try? system.defaults(), defaults != lastDefaults else { return }
        lastDefaults = defaults
        continuation.yield(.defaultsChanged(defaults))
    }
}
