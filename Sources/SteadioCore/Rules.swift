import Foundation

/// "When Zoom is running, use the headset" (M5).
///
/// A rule names a condition and the devices to use while it holds. Rules
/// come before the ranking, in order: for each role, the first enabled
/// rule that matches and whose device can be used wins. A role a rule
/// leaves out, or whose device isn't connected, falls through to the
/// next rule and then the ranking. A device picked by hand still wins.
public struct Rule: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var isEnabled: Bool
    public var condition: Condition
    /// The device UID to use per role while the condition holds; nil
    /// leaves that role to later rules and the ranking.
    public var output: String?
    public var input: String?

    public init(id: UUID = UUID(), isEnabled: Bool = true, condition: Condition, output: String? = nil, input: String? = nil) {
        self.id = id
        self.isEnabled = isEnabled
        self.condition = condition
        self.output = output
        self.input = input
    }

    public subscript(role: DefaultRole) -> String? {
        get {
            switch role {
            case .output: output
            case .input: input
            case .systemOutput: nil // alerts follow the ranking
            }
        }
        set {
            switch role {
            case .output: output = newValue
            case .input: input = newValue
            case .systemOutput: break
            }
        }
    }

    /// What has to be true for the rule to apply.
    public enum Condition: Sendable, Equatable, Codable {
        /// An app is running, by bundle ID; `name` is for display (S-51).
        case appRunning(bundleID: String, name: String)
        /// An external display is connected, by `DisplayInfo.id` (S-52).
        case displayConnected(id: String, name: String)

        public func holds(in context: RuleContext) -> Bool {
            switch self {
            case let .appRunning(bundleID, _): context.runningApps.contains(bundleID)
            case let .displayConnected(id, _): context.displays.contains(id)
            }
        }

        /// "Zoom is running", "LG UltraFine is connected".
        public var summary: String {
            switch self {
            case let .appRunning(_, name): "\(name) is running"
            case let .displayConnected(_, name): "\(name) is connected"
            }
        }
    }
}

/// What the rules' conditions are checked against: a snapshot of the Mac.
public struct RuleContext: Sendable, Equatable {
    /// Bundle IDs of running apps.
    public var runningApps: Set<String>
    /// IDs of connected external displays.
    public var displays: Set<String>

    public init(runningApps: Set<String> = [], displays: Set<String> = []) {
        self.runningApps = runningApps
        self.displays = displays
    }
}

extension RuleContext {
    /// Only what `rules` look at: the apps and displays their conditions
    /// name. Rules match the same against it as against the whole context,
    /// but it only changes when a rule's outcome could, so the menu can
    /// depend on it without redrawing at every app launch (S-66).
    public func relevant(to rules: [Rule]) -> RuleContext {
        var apps = Set<String>(), screens = Set<String>()
        for rule in rules {
            switch rule.condition {
            case let .appRunning(bundleID, _): apps.insert(bundleID)
            case let .displayConnected(id, _): screens.insert(id)
            }
        }
        return RuleContext(runningApps: runningApps.intersection(apps), displays: displays.intersection(screens))
    }
}

extension Array where Element == Rule {
    /// The first rule that applies to `role`, and the device it wants,
    /// among devices in `usable`.
    public func match(_ role: DefaultRole, context: RuleContext, usable: Set<String>) -> (rule: Rule, uid: String)? {
        for rule in self where rule.isEnabled && rule.condition.holds(in: context) {
            if let uid = rule[role], usable.contains(uid) { return (rule, uid) }
        }
        return nil
    }
}
