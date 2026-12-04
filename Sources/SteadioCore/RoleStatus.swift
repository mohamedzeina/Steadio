import Foundation

/// What the menu says about one default: which device is in use and why
/// (S-55 in its first form).
public struct RoleStatus: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        /// Your device at this rank (0 = top) out of `of` ranked.
        case ranked(rank: Int, of: Int)
        /// Nothing ranked for this role, so macOS decides.
        case macOSChoice
        /// Devices are ranked, but none of them is connected.
        case noRankedDeviceConnected
        /// The device in use isn't the one the ranking wants: picked by
        /// hand, or Steadio is about to switch. `preferred` is the name of
        /// the ranked device.
        case differsFromRanking(preferred: String)
        case paused
        /// You picked this device by hand; it wins over the ranking until
        /// it disconnects.
        case manualPick
        /// Something kept switching this back, so Steadio stopped
        /// correcting it until `until` (S-41).
        case backedOff(until: Date)
        /// Automatic switching is turned off in Settings.
        case off
    }

    /// Name of the device in use, nil if there's none.
    public let deviceName: String?
    public let reason: Reason

    /// One short line for the menu, under the device name.
    public var detail: String {
        switch reason {
        case let .ranked(rank, count): count == 1 ? "Your only ranked device" : "Your #\(rank + 1) of \(count)"
        case .macOSChoice: "macOS's choice · nothing ranked"
        case .noRankedDeviceConnected: "None of your ranked devices is connected"
        case let .differsFromRanking(preferred): "Your #1 available is \(preferred)"
        case .paused: "Steadio is paused"
        case .manualPick: "Your pick · ranking resumes when it disconnects"
        case let .backedOff(until):
            "Something keeps switching this · retrying at \(until.formatted(date: .omitted, time: .shortened))"
        case .off: "Automatic switching is off"
        }
    }

    public init(deviceName: String?, reason: Reason) {
        self.deviceName = deviceName
        self.reason = reason
    }

    public init(
        _ role: DefaultRole,
        devices: [AudioDevice],
        defaults: DefaultDevices,
        priorities: Priorities,
        paused: Bool,
        enabled: Bool = true,
        manualPick: String? = nil,
        backedOffUntil: Date? = nil
    ) {
        let current = defaults[role]
        deviceName = current.map { uid in devices.first { $0.uid == uid }?.name ?? uid }
        if !enabled {
            reason = .off
            return
        }
        if paused {
            reason = .paused
            return
        }
        if let backedOffUntil {
            reason = .backedOff(until: backedOffUntil)
            return
        }
        if let manualPick, manualPick == current {
            reason = .manualPick
            return
        }
        switch PolicyEngine.choose(role, devices: devices, ranked: priorities[role]) {
        case .noPriorities:
            reason = .macOSChoice
        case .noRankedDeviceConnected:
            reason = .noRankedDeviceConnected
        case let .use(uid, rank):
            if uid == current {
                reason = .ranked(rank: rank, of: priorities[role].count)
            } else {
                reason = .differsFromRanking(preferred: devices.first { $0.uid == uid }?.name ?? uid)
            }
        }
    }
}
