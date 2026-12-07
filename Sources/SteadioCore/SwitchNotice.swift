/// The words of the notification for one apply (S-60): what Steadio
/// switched to, and why, in a sentence.
public struct SwitchNotice: Sendable, Equatable {
    public let title: String
    public let body: String

    /// - Parameter name: a device's display name from its UID.
    /// Nil when nothing worth telling happened (failures, alerts only).
    public init?(_ actions: [AutoSwitcher.Action], name: (String) -> String) {
        let done = actions.filter { $0.succeeded && $0.role != .systemOutput }
        guard let first = done.first else { return nil }

        let devices = done.map { name($0.uid) }
        let roles = done.map { $0.role.label.lowercased() }.joined(separator: " and ")
        if Set(devices).count == 1 {
            // "Using AirPods Pro for output and input"
            title = "Using \(devices[0]) for \(roles)"
        } else {
            // "Output: AirPods Pro · Input: MacBook Pro Microphone"
            title = done.map { "\($0.role.label): \(name($0.uid))" }.joined(separator: " · ")
        }
        // The reason comes from the first switch; one apply has one cause
        // in practice (a device came or went, or a rule started or ended).
        body = Self.reason(first, device: name(first.uid), from: first.from.map(name))
    }

    static func reason(_ action: AutoSwitcher.Action, device: String, from: String?) -> String {
        switch action.cause {
        case let .ranking(rank):
            let why = rank == 0
                ? "\(device) is first in your ranking."
                : "\(device) is the highest you ranked that's connected."
            guard let from, from != device else { return why }
            return "macOS switched to \(from). " + why
        case let .rule(summary):
            // The summary starts with an app or display name, whose
            // casing is its own ("iTerm", "zoom.us").
            return "\(summary), so your rule applies."
        case .fallback:
            guard let from else { return "Your ranked devices can't be used right now." }
            return "\(from) can't be used right now."
        }
    }
}
