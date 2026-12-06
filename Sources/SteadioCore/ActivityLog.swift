import Foundation

/// Recent switches and who made them, newest first (S-63). Shown in
/// Settings → Activity and copied into bug reports.
public struct ActivityLog: Sendable, Equatable {
    public struct Entry: Sendable, Equatable, Identifiable {
        public enum Kind: Sendable, Equatable {
            case steadio(AutoSwitcher.Cause)
            case failed(AutoSwitcher.Cause)
            case macOS
            case you
            /// Changed by macOS or by you; nothing ranked to tell.
            case unknown
            case backedOff(until: Date)
        }

        public let id = UUID()
        public let date: Date
        public let role: DefaultRole
        public let deviceName: String
        public let kind: Kind

        public init(date: Date, role: DefaultRole, deviceName: String, kind: Kind) {
            self.date = date
            self.role = role
            self.deviceName = deviceName
            self.kind = kind
        }

        /// "Output → AirPods Pro"
        public var title: String {
            switch kind {
            case .backedOff: "\(role.label): stopped correcting"
            default: "\(role.label) → \(deviceName)"
            }
        }

        /// Who and why: "Steadio · your #1", "Rule · Zoom is running".
        public var detail: String {
            switch kind {
            case let .steadio(cause): "Steadio · \(cause.label)"
            case let .failed(cause): "Steadio couldn't switch · \(cause.label)"
            case .macOS: "macOS"
            case .you: "You · your pick wins until it disconnects"
            case .unknown: "macOS or you"
            case let .backedOff(until):
                "Something kept switching it back · retrying at \(until.formatted(date: .omitted, time: .shortened))"
            }
        }

        public var isSteadio: Bool {
            if case .steadio = kind { true } else { false }
        }
    }

    public private(set) var entries: [Entry] = []
    public let limit: Int

    public init(limit: Int = 200) {
        self.limit = limit
    }

    public mutating func add(_ entry: Entry) {
        entries.insert(entry, at: 0)
        if entries.count > limit { entries.removeLast(entries.count - limit) }
    }

    public mutating func clear() {
        entries = []
    }

    /// Plain text, oldest first, for pasting into a bug report.
    public func text(timeZone: TimeZone = .current) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withFullDate, .withFullTime, .withFractionalSeconds]
        return entries.reversed()
            .map { "\(formatter.string(from: $0.date))  \($0.title)  (\($0.detail))" }
            .joined(separator: "\n")
    }
}

extension AutoSwitcher.Cause {
    /// "your #1", "Zoom is running", "stand-in"
    public var label: String {
        switch self {
        case let .ranking(rank): rank == 0 ? "top of your ranking" : "#\(rank + 1) in your ranking"
        case let .rule(summary): "rule: \(summary)"
        case .fallback: "stand-in"
        }
    }
}

extension DefaultRole {
    /// "Output", "Input", "Alerts"
    public var label: String {
        switch self {
        case .output: "Output"
        case .input: "Input"
        case .systemOutput: "Alerts"
        }
    }
}
