import Foundation

/// Applies the priority policy when the set of devices changes (S-32).
///
/// When a device connects, macOS moves the defaults to it in the same
/// second, *after* the device appears. Switching straight away would be
/// undone by macOS, so the switcher waits until the audio system has been
/// quiet for `settle` after a device change, then applies the plan once.
/// A burst of changes (both halves of a headset, several defaults moving)
/// therefore leads to a single apply.
///
/// It only acts after device changes, wake and launch. A default changing
/// on its own, e.g. the user picking a device in Control Center, is left
/// alone: telling those apart from macOS's own switches is S-34.
@MainActor
public final class AutoSwitcher {
    /// What the switcher did, for the menu and diagnostics (S-55, S-63).
    public struct Action: Sendable, Equatable {
        public let role: DefaultRole
        public let uid: String
        public let rank: Int
        public let succeeded: Bool
    }

    public private(set) var lastActions: [Action] = []
    public var onApply: (([Action]) -> Void)?

    private let audio: any AudioSystem
    private let priorities: () -> Priorities
    /// While true, nothing is switched. Read at apply time.
    public var isPaused: () -> Bool = { false }
    private let settle: Duration
    private var listening: Task<Void, Never>?
    private var pending: Task<Void, Never>?

    /// - Parameters:
    ///   - priorities: read at apply time, so edits take effect next time.
    ///   - settle: how long things must be quiet before applying.
    public init(audio: any AudioSystem, settle: Duration = .milliseconds(1500), priorities: @escaping () -> Priorities) {
        self.audio = audio
        self.settle = settle
        self.priorities = priorities
    }

    /// Follow device changes until `stop()`, and apply once now (launch).
    public func start() {
        guard listening == nil else { return }
        let stream = audio.events()
        listening = Task { [weak self] in
            for await event in stream {
                self?.handle(event)
            }
        }
        scheduleApply()
    }

    public func stop() {
        listening?.cancel()
        pending?.cancel()
        listening = nil
        pending = nil
    }

    /// Something happened that may have changed which devices are around,
    /// such as waking from sleep: apply once things settle.
    public func scheduleApply() {
        pending?.cancel()
        pending = Task { [weak self, settle] in
            try? await Task.sleep(for: settle)
            guard !Task.isCancelled else { return }
            self?.applyNow()
        }
    }

    /// Bring the defaults in line with the priorities, now. Returns what
    /// it changed; nothing when everything is already right.
    @discardableResult
    public func applyNow() -> [Action] {
        // Applying now makes a scheduled apply pointless.
        pending?.cancel()
        pending = nil
        guard !isPaused() else { return [] }
        guard let devices = try? audio.devices(), let current = try? audio.defaults() else { return [] }
        let plan = PolicyEngine.plan(devices: devices, priorities: priorities())
        let actions = plan.changes(from: current).map { change in
            let rank: Int
            if case let .use(_, r) = plan[change.role] { rank = r } else { rank = 0 }
            let succeeded = (try? audio.setDefault(change.role, to: change.uid)) != nil
            return Action(role: change.role, uid: change.uid, rank: rank, succeeded: succeeded)
        }
        if !actions.isEmpty {
            lastActions = actions
            onApply?(actions)
        }
        return actions
    }

    func handle(_ event: AudioSystemEvent) {
        switch event {
        case .devicesChanged:
            scheduleApply()
        case .defaultsChanged:
            // Part of a burst that started with a device change: macOS is
            // still moving things, so wait for it to finish. Otherwise
            // it's a change on its own, which isn't ours to undo (yet).
            if pending != nil { scheduleApply() }
        }
    }
}
