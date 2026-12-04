/// Ranked device UIDs for each default, most preferred first.
///
/// Disconnected devices stay in the lists: when they come back, they take
/// their place again. Saving these between launches is S-30.
public struct Priorities: Sendable, Equatable, Codable {
    public var output: [String]
    public var input: [String]
    /// Where alerts play. Empty means Steadio leaves the alerts device alone.
    public var systemOutput: [String]

    public init(output: [String] = [], input: [String] = [], systemOutput: [String] = []) {
        self.output = output
        self.input = input
        self.systemOutput = systemOutput
    }

    public subscript(role: DefaultRole) -> [String] {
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

/// What the policy wants for one default, and why.
public enum Choice: Sendable, Equatable {
    /// Use this device. `rank` is its position in the priority list
    /// (0 = top), so the UI can say "your #2 output".
    case use(uid: String, rank: Int)
    /// No opinion: nothing is ranked for this role.
    case noPriorities
    /// Devices are ranked, but none of them is connected and able to fill
    /// the role. Steadio leaves macOS's choice alone rather than guess.
    case noRankedDeviceConnected

    public var uid: String? {
        if case let .use(uid, _) = self { uid } else { nil }
    }
}

/// The policy's answer for all three defaults.
public struct Plan: Sendable, Equatable {
    public var output: Choice
    public var input: Choice
    public var systemOutput: Choice

    public subscript(role: DefaultRole) -> Choice {
        switch role {
        case .output: output
        case .input: input
        case .systemOutput: systemOutput
        }
    }

    /// The `setDefault` calls needed to get from `current` to this plan,
    /// in role order. Empty when everything is already where it should be.
    public func changes(from current: DefaultDevices) -> [(role: DefaultRole, uid: String)] {
        DefaultRole.allCases.compactMap { role in
            guard let uid = self[role].uid, current[role] != uid else { return nil }
            return (role, uid)
        }
    }
}

/// Decides which devices macOS should use.
///
/// Pure: it never touches CoreAudio, so it can be tested with plain
/// values. The caller reads the devices, asks for a plan and applies the
/// changes.
public enum PolicyEngine {
    public static func plan(devices: [AudioDevice], priorities: Priorities) -> Plan {
        Plan(
            output: choose(.output, devices: devices, ranked: priorities.output),
            input: choose(.input, devices: devices, ranked: priorities.input),
            systemOutput: choose(.systemOutput, devices: devices, ranked: priorities.systemOutput)
        )
    }

    /// The highest-ranked connected device that can fill `role`. A UID
    /// listed twice keeps its first (higher) rank; devices that aren't
    /// ranked are never chosen.
    static func choose(_ role: DefaultRole, devices: [AudioDevice], ranked: [String]) -> Choice {
        guard !ranked.isEmpty else { return .noPriorities }
        let usable = Set(devices.filter { $0.supports(role.direction) }.map(\.uid))
        guard let rank = ranked.firstIndex(where: usable.contains) else {
            return .noRankedDeviceConnected
        }
        return .use(uid: ranked[rank], rank: rank)
    }
}
