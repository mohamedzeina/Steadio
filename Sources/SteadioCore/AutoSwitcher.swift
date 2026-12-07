import Foundation
import Observation

/// Applies the priority policy when the set of devices changes (S-32), and
/// respects devices you pick by hand (S-34).
///
/// When a device connects, macOS moves the defaults to it in the same
/// second, *after* the device appears. Switching straight away would be
/// undone by macOS, so the switcher waits until the audio system has been
/// quiet for `settle` after a device change, then applies the plan once.
/// A burst of changes (both halves of a headset, several defaults moving)
/// therefore leads to a single apply.
///
/// CoreAudio never says who changed a default, so the switcher tells them
/// apart by timing:
/// - a change while things are settling (after a device change, wake or
///   launch) is macOS's, and gets corrected;
/// - a change Steadio made itself is recognised and ignored;
/// - any other change is the user's (Sound menu, Control Center, another
///   app). It becomes a manual pick that wins over the ranking until that
///   device disconnects or `clearManualPick` is called.
///
/// If something keeps undoing its corrections, it stops correcting that
/// role for a while rather than fighting forever (`Guard`, S-41).
@MainActor
@Observable
public final class AutoSwitcher {
    /// What the switcher did, for the menu and diagnostics (S-55, S-63).
    public struct Action: Sendable, Equatable {
        public let role: DefaultRole
        public let uid: String
        /// Position in the ranking; -1 when a rule chose the device.
        public let rank: Int
        public let succeeded: Bool
        /// Why Steadio chose this device (S-63).
        public let cause: Cause
        /// The device in use before, usually macOS's pick.
        public let from: String?

        public init(role: DefaultRole, uid: String, rank: Int, succeeded: Bool, cause: Cause? = nil, from: String? = nil) {
            self.role = role
            self.uid = uid
            self.rank = rank
            self.succeeded = succeeded
            self.cause = cause ?? .ranking(rank: rank)
            self.from = from
        }
    }

    /// Why Steadio switched.
    public enum Cause: Sendable, Equatable {
        case ranking(rank: Int)
        /// A rule; `summary` is its condition ("Zoom is running").
        case rule(summary: String)
        /// A stand-in for a device that can't be used (S-43, S-35).
        case fallback
    }

    /// A default that changed without Steadio, and who probably changed it.
    public struct Sighting: Sendable, Equatable {
        public enum Source: Sendable, Equatable {
            /// While settling after a device change, wake or launch.
            case macOS
            /// Any other time, with something ranked: a manual pick.
            case you
            /// Nothing ranked for the role, so Steadio can't tell.
            case unknown
        }
        public let role: DefaultRole
        public let uid: String
        public let source: Source
    }

    public private(set) var lastActions: [Action] = []
    /// Devices picked by hand, by role; they win over the ranking.
    public private(set) var manualPicks: [DefaultRole: String] = [:]
    /// Roles Steadio has stopped correcting, and until when, because
    /// something keeps switching them back (S-41).
    public private(set) var backedOff: [DefaultRole: Date] = [:]

    /// Flip-flop guard: more than `maxCorrections` corrections of one role
    /// within `correctionWindow` means something is fighting back, so stop
    /// correcting that role for `backOff`.
    public struct Guard: Sendable {
        public var maxCorrections = 3
        public var correctionWindow: TimeInterval = 60
        public var backOff: TimeInterval = 5 * 60
        public init() {}
    }

    @ObservationIgnored public var onApply: (([Action]) -> Void)?
    /// Called for each default changed by someone else (S-63).
    @ObservationIgnored public var onObserve: ((Sighting) -> Void)?
    /// Called when Steadio stops correcting a role for a while (S-41).
    @ObservationIgnored public var onBackOff: ((DefaultRole, Date) -> Void)?
    /// While true, nothing is switched. Read at apply time.
    @ObservationIgnored public var isPaused: () -> Bool = { false }
    /// Connected devices that can't be used right now (the built-in mic
    /// with the lid closed). Read at apply time.
    @ObservationIgnored public var unavailable: () -> Set<String> = { [] }
    /// Devices never to choose, per role (S-35). Read at apply time.
    @ObservationIgnored public var ignored: () -> Priorities = { Priorities() }
    /// Rules, checked before the ranking, and what they're checked
    /// against (M5). Read at apply time.
    @ObservationIgnored public var rules: () -> [Rule] = { [] }
    @ObservationIgnored public var context: () -> RuleContext = { RuleContext() }

    @ObservationIgnored private let audio: any AudioSystem
    @ObservationIgnored private let priorities: () -> Priorities
    @ObservationIgnored private let settle: Duration
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var pending: Task<Void, Never>?
    /// Whether the settle in progress follows a device connecting or
    /// disconnecting. Corrections then are routine (macOS moves to every
    /// new headset), so they don't count toward the flip-flop guard.
    @ObservationIgnored private var settlingAfterDeviceChange = false
    /// Applies scheduled for when a role's back-off ends.
    @ObservationIgnored private var backOffTimers: [DefaultRole: Task<Void, Never>] = [:]
    /// Events handled so far, so tests can wait for the switcher to catch up.
    @ObservationIgnored private(set) var handledEvents = 0
    /// Waiting for things to go quiet before applying.
    var isSettling: Bool { pending != nil }
    /// The defaults as last seen, to work out which roles an event changed.
    @ObservationIgnored private var known = DefaultDevices()
    /// Switches Steadio just asked for, so their echo isn't taken as the
    /// user's.
    @ObservationIgnored private var expected: [DefaultRole: String] = [:]
    @ObservationIgnored private let flipFlop: Guard
    @ObservationIgnored private let now: () -> Date
    /// When each role was corrected; pruned to the guard's window on use.
    @ObservationIgnored private var corrections: [DefaultRole: [Date]] = [:]

    /// - Parameters:
    ///   - priorities: read at apply time, so edits take effect next time.
    ///   - settle: how long things must be quiet before applying.
    ///   - flipFlop: when to stop correcting a role that keeps flipping.
    ///   - now: the clock, replaceable in tests.
    public init(
        audio: any AudioSystem,
        settle: Duration = .milliseconds(1500),
        flipFlop: Guard = Guard(),
        now: @escaping () -> Date = Date.init,
        priorities: @escaping () -> Priorities
    ) {
        self.audio = audio
        self.settle = settle
        self.flipFlop = flipFlop
        self.now = now
        self.priorities = priorities
    }

    /// Whether Steadio has stopped correcting `role` for now.
    public func isBackedOff(_ role: DefaultRole) -> Bool {
        backedOff[role].map { $0 > now() } ?? false
    }

    /// Start correcting `role` again (or every role) and apply now.
    public func retry(_ role: DefaultRole? = nil) {
        if let role {
            backedOff[role] = nil
            corrections[role] = nil
            backOffTimers.removeValue(forKey: role)?.cancel()
        } else {
            backedOff = [:]
            corrections = [:]
            backOffTimers.values.forEach { $0.cancel() }
            backOffTimers = [:]
        }
        applyNow()
    }

    /// Follow device changes until `stop()`, and apply once things settle
    /// (launch).
    public func start() {
        guard listening == nil else { return }
        let stream = audio.events()
        known = (try? audio.defaults()) ?? DefaultDevices()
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
        backOffTimers.values.forEach { $0.cancel() }
        listening = nil
        pending = nil
        backOffTimers = [:]
        settlingAfterDeviceChange = false
    }

    /// Something happened that may have changed which devices are around,
    /// such as waking from sleep: apply once things settle.
    public func scheduleApply() {
        pending?.cancel()
        pending = Task { [weak self, settle] in
            try? await Task.sleep(for: settle)
            guard !Task.isCancelled else { return }
            // Only the settle itself ends settling. An apply in between
            // (a rule's context changing, resume, a settings edit) leaves
            // it running, so macOS's switches that follow are still seen
            // as macOS's rather than as your picks.
            guard let self else { return }
            pending = nil
            let routine = settlingAfterDeviceChange
            settlingAfterDeviceChange = false
            apply(countingCorrections: !routine)
        }
    }

    /// Something the rules look at changed (an app launched or quit, a
    /// display came or went): apply straight away. Nothing else is
    /// moving, so there's no need to wait.
    public func contextChanged() {
        applyNow()
    }

    /// You switched `role` to `uid` in Steadio itself (the menu or the
    /// shortcut). It's your pick until the device disconnects, even if
    /// it lands while things settle, when a change would otherwise be
    /// taken for macOS's.
    public func notePick(_ role: DefaultRole, uid: String) {
        expected[role] = uid // its echo isn't news
        if !priorities()[role].isEmpty || rules().contains(where: { $0.isEnabled && $0[role] != nil }) {
            manualPicks[role] = uid
        }
        onObserve?(Sighting(role: role, uid: uid, source: .you))
    }

    /// Forget a manual pick, so the ranking applies again. Nil: all roles.
    public func clearManualPick(_ role: DefaultRole? = nil) {
        if let role { manualPicks[role] = nil } else { manualPicks = [:] }
    }

    /// Bring the defaults in line with the priorities, now, leaving roles
    /// with a manual pick alone. Returns what it changed.
    @discardableResult
    public func applyNow() -> [Action] {
        apply(countingCorrections: true)
    }

    /// A device Steadio moved to because the one in use couldn't be (or
    /// mustn't be) used, and the device it moved off.
    public struct StandIn: Sendable, Equatable {
        public let uid: String
        public let replaced: String?
    }

    /// Stand-ins Steadio chose that are still in use, per role.
    public private(set) var standIns: [DefaultRole: StandIn] = [:]

    private func apply(countingCorrections: Bool) -> [Action] {
        guard !isPaused() else { return [] }
        // A pick of a device that can't be used (the built-in mic with the
        // lid closed) ends: you can't have meant a dead mic.
        let dead = unavailable()
        manualPicks = manualPicks.filter { $0.key.direction != .input || !dead.contains($0.value) }
        guard let devices = try? audio.devices(), let current = try? audio.defaults() else { return [] }
        known = current
        let plan = PolicyEngine.plan(devices: devices, priorities: priorities(),
                                     unavailable: unavailable(), ignored: ignored(),
                                     rules: rules(), context: context(), current: current)
        // Back-offs that have run out are forgotten.
        backedOff = backedOff.filter { $0.value > now() }
        let actions = plan.changes(from: current)
            .filter { manualPicks[$0.role] == nil && !isBackedOff($0.role) }
            .filter { !countingCorrections || allowCorrection(of: $0.role) }
            .map { change in
                let rank: Int
                let cause: Cause
                // A fallback is ranked below everything you ranked; a
                // rule above it.
                switch plan[change.role] {
                case let .use(_, r):
                    rank = r
                    cause = .ranking(rank: r)
                case let .rule(_, id):
                    rank = -1
                    cause = .rule(summary: rules().first { $0.id == id }?.condition.summary ?? "a rule")
                default:
                    rank = priorities()[change.role].count
                    cause = .fallback
                }
                expected[change.role] = change.uid
                let succeeded = (try? audio.setDefault(change.role, to: change.uid)) != nil
                if !succeeded { expected[change.role] = nil }
                if succeeded {
                    standIns[change.role] = cause == .fallback ? StandIn(uid: change.uid, replaced: current[change.role]) : nil
                }
                return Action(role: change.role, uid: change.uid, rank: rank, succeeded: succeeded, cause: cause,
                              from: current[change.role])
            }
        if !actions.isEmpty {
            lastActions = actions
            onApply?(actions)
        }
        return actions
    }

    /// Count a correction of `role`; false if it would be one too many,
    /// which starts the back-off instead.
    private func allowCorrection(of role: DefaultRole) -> Bool {
        let time = now()
        var recent = (corrections[role] ?? []).filter { time.timeIntervalSince($0) < flipFlop.correctionWindow }
        guard recent.count < flipFlop.maxCorrections else {
            backedOff[role] = time.addingTimeInterval(flipFlop.backOff)
            corrections[role] = nil
            onBackOff?(role, time.addingTimeInterval(flipFlop.backOff))
            // Try again once the back-off ends, as the menu promises.
            backOffTimers[role]?.cancel()
            backOffTimers[role] = Task { [weak self, backOff = flipFlop.backOff] in
                try? await Task.sleep(for: .seconds(backOff))
                guard !Task.isCancelled else { return }
                self?.backOffTimers[role] = nil
                self?.applyNow()
            }
            return false
        }
        recent.append(time)
        corrections[role] = recent
        return true
    }

    func handle(_ event: AudioSystemEvent) {
        handledEvents += 1
        switch event {
        case let .devicesChanged(devices):
            // A manual pick lasts until its device goes away.
            let connected = Set(devices.map(\.uid))
            manualPicks = manualPicks.filter { connected.contains($0.value) }
            settlingAfterDeviceChange = true
            scheduleApply()

        case let .defaultsChanged(new):
            let changed = DefaultRole.allCases.filter { new[$0] != known[$0] }
            known = new
            // A stand-in ends once something else is in use.
            standIns = standIns.filter { new[$0.key] == $0.value.uid }
            let settling = pending != nil
            // Steadio's own switch can show up merged into another event,
            // or after a later apply already saw it: either way it's done.
            for role in DefaultRole.allCases where !changed.contains(role) && expected[role] != nil && expected[role] == new[role] {
                expected[role] = nil
            }
            for role in changed {
                guard let uid = new[role] else { continue }
                if expected[role] == uid {
                    expected[role] = nil // Steadio's own switch
                    continue
                }
                // Something else won over the switch Steadio asked for.
                expected[role] = nil
                if settling {
                    // macOS still moving things after a device change.
                    onObserve?(Sighting(role: role, uid: uid, source: .macOS))
                } else if !priorities()[role].isEmpty || rules().contains(where: { $0.isEnabled && $0[role] != nil }) {
                    manualPicks[role] = uid
                    onObserve?(Sighting(role: role, uid: uid, source: .you))
                } else {
                    onObserve?(Sighting(role: role, uid: uid, source: .unknown))
                }
            }
            // Wait for macOS to finish before correcting it.
            if settling { scheduleApply() }
        }
    }
}
