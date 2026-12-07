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
        /// The device in use is a stand-in: your ranked devices, and the
        /// one in use before, can't be used right now (lid closed, S-43).
        case fallback
        /// Steadio moved to this device because the one before,
        /// `movedOff`, couldn't or mustn't be used (ignored, or the mic
        /// with the lid closed).
        case standIn(movedOff: String)
        /// A rule chose this device; `summary` is its condition, like
        /// "Zoom is running" (M5).
        case rule(summary: String)
        /// A rule applies but another device is in use for now.
        case ruleWants(preferred: String, summary: String)
    }

    /// Name of the device in use, nil if there's none.
    public let deviceName: String?
    public let reason: Reason

    /// One short line for the menu, under the device name.
    public var detail: String {
        switch reason {
        case let .ranked(rank, count):
            count == 1 ? "Your only ranked device" : rank == 0 ? "Top of your ranking" : "#\(rank + 1) in your ranking"
        case .macOSChoice: "macOS's choice · nothing ranked"
        case .noRankedDeviceConnected: "macOS's choice for now"
        case let .differsFromRanking(preferred): "Your ranking prefers \(preferred)"
        case .paused: "Steadio is paused"
        case .manualPick: "Your pick · until it disconnects"
        case let .backedOff(until):
            "Something keeps switching this · retrying at \(until.formatted(date: .omitted, time: .shortened))"
        case .off: "Automatic switching is off"
        case .fallback: "Stand-in · your ranked devices can't be used"
        case let .standIn(movedOff): "Stand-in · moved off \(movedOff)"
        case let .rule(summary): "Rule · \(summary)"
        case let .ruleWants(preferred, summary): "\(summary) · rule wants \(preferred)"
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
        backedOffUntil: Date? = nil,
        unavailable: Set<String> = [],
        ignored: [String] = [],
        rules: [Rule] = [],
        context: RuleContext = RuleContext(),
        standIn: AutoSwitcher.StandIn? = nil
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
        let present = Set(devices.filter { $0.canBeDefault(role) && !unavailable.contains($0.uid) }.map(\.uid))
        if let match = rules.match(role, context: context, usable: present) {
            let summary = match.rule.condition.summary
            reason = match.uid == current
                ? .rule(summary: summary)
                : .ruleWants(preferred: devices.first { $0.uid == match.uid }?.name ?? match.uid, summary: summary)
            return
        }
        let usable = devices.filter { !unavailable.contains($0.uid) && !ignored.contains($0.uid) }
        let choice = PolicyEngine.choose(role, devices: usable, ranked: priorities[role])
        // Steadio's own stand-in, unless a ranked device is back to use.
        if let standIn, standIn.uid == current, choice.uid == nil, let replaced = standIn.replaced {
            reason = .standIn(movedOff: devices.first { $0.uid == replaced }?.name ?? replaced)
            return
        }
        switch choice {
        case .noPriorities:
            reason = .macOSChoice
        case .noRankedDeviceConnected, .fallback, .rule:
            // With the lid closed the built-in mic is still connected,
            // just not usable; say so rather than "not connected".
            let rankedButUnavailable = priorities[role].contains(where: unavailable.contains)
            reason = rankedButUnavailable && current.map { !unavailable.contains($0) } == true
                ? .fallback : .noRankedDeviceConnected
        case let .use(uid, rank):
            if uid == current {
                reason = .ranked(rank: rank, of: priorities[role].count)
            } else {
                reason = .differsFromRanking(preferred: devices.first { $0.uid == uid }?.name ?? uid)
            }
        }
    }
}
