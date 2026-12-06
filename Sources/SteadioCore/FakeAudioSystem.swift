import Foundation

/// An in-memory audio system for tests and previews.
///
/// Simulate the outside world with `connect`, `disconnect` and
/// `simulateSystemSwitch` (macOS changing a default on its own, like when
/// AirPods connect), then check what the code under test did via
/// `defaults()` and `setDefaultCalls`.
public final class FakeAudioSystem: AudioSystem, @unchecked Sendable {
    private let lock = NSLock()
    private var connected: [AudioDevice]
    private var current: DefaultDevices
    private var continuations: [UUID: AsyncStream<AudioSystemEvent>.Continuation] = [:]
    private var calls: [(DefaultRole, String)] = []
    private var delivered = 0

    /// How many events went out, counted once per listening stream. Tests
    /// compare it with what the code under test has handled.
    public var deliveredEvents: Int { lock.withLock { delivered } }

    public init(devices: [AudioDevice] = [], defaults: DefaultDevices = DefaultDevices()) {
        connected = devices
        current = defaults
    }

    // MARK: AudioSystem

    public func devices() throws -> [AudioDevice] {
        lock.withLock { connected }
    }

    public func defaults() throws -> DefaultDevices {
        lock.withLock { current }
    }

    public func setDefault(_ role: DefaultRole, to uid: String) throws {
        let changed = try lock.withLock { () throws -> DefaultDevices? in
            calls.append((role, uid))
            guard let device = connected.first(where: { $0.uid == uid }) else {
                throw AudioSystemError.deviceNotFound(uid)
            }
            guard device.supports(role.direction) else {
                throw AudioSystemError.unsupported(device: device.name, role: role)
            }
            guard current[role] != uid else { return nil }
            current[role] = uid
            return current
        }
        if let changed { emit(.defaultsChanged(changed)) }
    }

    public func events() -> AsyncStream<AudioSystemEvent> {
        AsyncStream { continuation in
            let id = UUID()
            lock.withLock { continuations[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.lock.withLock { _ = self?.continuations.removeValue(forKey: id) }
            }
        }
    }

    // MARK: Simulating the outside world

    /// Every `setDefault` call so far, in order, including failed ones.
    public var setDefaultCalls: [(role: DefaultRole, uid: String)] {
        lock.withLock { calls.map { (role: $0.0, uid: $0.1) } }
    }

    /// A device appears, like plugging in headphones.
    public func connect(_ device: AudioDevice) {
        let list = lock.withLock { () -> [AudioDevice] in
            connected.removeAll { $0.uid == device.uid }
            connected.append(device)
            return connected
        }
        emit(.devicesChanged(list))
    }

    /// A device goes away. Like CoreAudio, any default it held moves to
    /// another device that supports the role, or becomes nil.
    public func disconnect(_ uid: String) {
        let (list, defaultsChanged) = lock.withLock { () -> ([AudioDevice], DefaultDevices?) in
            connected.removeAll { $0.uid == uid }
            var changed = false
            for role in DefaultRole.allCases where current[role] == uid {
                current[role] = connected.first { $0.supports(role.direction) }?.uid
                changed = true
            }
            return (connected, changed ? current : nil)
        }
        emit(.devicesChanged(list))
        if let defaultsChanged { emit(.defaultsChanged(defaultsChanged)) }
    }

    /// macOS changes a default by itself, bypassing `setDefault`.
    public func simulateSystemSwitch(_ role: DefaultRole, to uid: String?) {
        let changed = lock.withLock { () -> DefaultDevices in
            current[role] = uid
            return current
        }
        emit(.defaultsChanged(changed))
    }

    private func emit(_ event: AudioSystemEvent) {
        let targets = lock.withLock {
            delivered += continuations.count
            return Array(continuations.values)
        }
        for continuation in targets { continuation.yield(event) }
    }
}
