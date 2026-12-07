import Foundation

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

    /// A role missing from the file (written by another version) is empty.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        output = try container.decodeIfPresent([String].self, forKey: .output) ?? []
        input = try container.decodeIfPresent([String].self, forKey: .input) ?? []
        systemOutput = try container.decodeIfPresent([String].self, forKey: .systemOutput) ?? []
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
    /// None of the ranked devices can be used, and the device in use
    /// can't either (the built-in mic with the lid closed): use this one
    /// instead, so there's still a working device (S-43).
    case fallback(uid: String)
    /// A rule applies and wants this device (M5).
    case rule(uid: String, ruleID: UUID)

    public var uid: String? {
        switch self {
        case let .use(uid, _), let .fallback(uid), let .rule(uid, _): uid
        case .noPriorities, .noRankedDeviceConnected: nil
        }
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
    /// - Parameters:
    ///   - unavailable: UIDs of inputs that are connected but can't be
    ///     used right now, like the built-in mic with the lid closed
    ///     (S-43). They're skipped as if disconnected, for input only.
    ///   - ignored: per role, devices never to choose (S-35). Like
    ///     unavailable ones, but only for that role.
    ///   - rules: checked before the ranking; first match wins (M5).
    ///   - context: what the rules' conditions are checked against.
    ///   - current: the defaults now. When one of them is unavailable or
    ///     ignored and nothing ranked can take over, the plan falls back
    ///     to another connected device rather than leave it in use.
    public static func plan(
        devices: [AudioDevice],
        priorities: Priorities,
        unavailable: Set<String> = [],
        ignored: Priorities = Priorities(),
        rules: [Rule] = [],
        context: RuleContext = RuleContext(),
        current: DefaultDevices = DefaultDevices()
    ) -> Plan {
        func decide(_ role: DefaultRole) -> Choice {
            // Rules first. A rule names its device on purpose, so the
            // ignore list doesn't apply, but a dead device still can't.
            // Only inputs go dead (the built-in mic with the lid closed);
            // a speaker on the same device still plays.
            let dead = role.direction == .input ? unavailable : []
            let present = Set(devices.filter { $0.supports(role.direction) && !dead.contains($0.uid) }.map(\.uid))
            if let match = rules.match(role, context: context, usable: present) {
                return .rule(uid: match.uid, ruleID: match.rule.id)
            }
            let blocked = dead.union(ignored[role])
            let usable = devices.filter { !blocked.contains($0.uid) }
            let choice = choose(role, devices: usable, ranked: priorities[role])
            guard choice.uid == nil, let now = current[role], blocked.contains(now),
                  let other = fallback(role, devices: usable) else { return choice }
            return .fallback(uid: other)
        }
        return Plan(output: decide(.output), input: decide(.input), systemOutput: decide(.systemOutput))
    }

    /// A device to use when nothing ranked will do: a device plugged in or
    /// paired with the Mac first, then an iPhone through Continuity, then
    /// virtual devices; within each, in the order CoreAudio lists them.
    static func fallback(_ role: DefaultRole, devices: [AudioDevice]) -> String? {
        func preference(_ device: AudioDevice) -> Int {
            switch device.transport {
            case .virtual, .aggregate: 2
            case .continuityCamera: 1
            default: 0
            }
        }
        let candidates = devices.filter { $0.supports(role.direction) }
        return candidates.enumerated()
            .min { (preference($0.element), $0.offset) < (preference($1.element), $1.offset) }?
            .element.uid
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
