import AppKit
import Observation
import os
import SteadioCore

/// Every switch also goes to the system log, so a problem leaves a record
/// after the Activity tab has moved on: `log show --predicate
/// 'subsystem == "io.github.mohamedzeina.steadio" && category == "switches"' --info`.
private let switchLog = Logger(subsystem: "io.github.mohamedzeina.steadio", category: "switches")

enum SettingsTab: Hashable {
    case general, devices, rules, activity, about
}

/// Everything the app shares between the menu and Settings, and the
/// background work that keeps devices where the user wants them.
@MainActor
@Observable
final class AppState {
    let menu: DeviceMenuModel
    let loginItem = LoginItem()
    let batteries = BatteryMonitor()

    /// Where Settings opens, so the menu can jump straight to a spot.
    var settingsTab: SettingsTab = .general
    var devicesRole: DefaultRole = .output

    /// The user's settings. Saved as soon as they change.
    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            save()
            // Turning automatic switching back on applies at once.
            if settings.autoSwitch && !oldValue.autoSwitch { switcher.applyNow() }
            // A new, edited or re-enabled rule may apply right now.
            else if settings.rules != oldValue.rules { switcher.applyNow() }
            if settings.rules != oldValue.rules { updateRuleState() }
            if settings.cycleShortcut != oldValue.cycleShortcut { registerShortcut() }
        }
    }
    private(set) var settingsError: String?

    /// While set and in the future, Steadio switches nothing.
    private(set) var pausedUntil: Date?
    var isPaused: Bool { pausedUntil.map { $0 > .now } ?? false }
    @ObservationIgnored private var resumeTask: Task<Void, Never>?

    /// Whether the MacBook's lid is closed, which cuts off its mic (S-43).
    private(set) var lidClosed = Lid.isClosed
    @ObservationIgnored private var lidMonitor: LidMonitor?
    /// Devices that are connected but can't be used: the built-in mic
    /// while the lid is closed.
    var unavailable: Set<String> { lidClosed ? Lid.unavailableWhenClosed(menu.devices) : [] }

    @ObservationIgnored private let welcome = WelcomeWindow()
    /// Windows open that make Steadio act like a normal app (Dock, ⌘-Tab,
    /// active traffic lights): Settings and the welcome. It steps back to
    /// the menu bar only when the last one closes.
    @ObservationIgnored private var regularWindows = 0
    @ObservationIgnored private var hotKey: HotKey?
    @ObservationIgnored private let hud = SwitchHUD()

    /// Notifications for Steadio's switches (S-60).
    let notifier = Notifier()

    /// Recent switches and who made them (S-63).
    private(set) var activity = ActivityLog()

    /// Running apps and connected displays, for rules (M5).
    let ruleContext = RuleContextMonitor()

    /// In-app updates (S-72).
    let updater = Updater()

    @ObservationIgnored private let audio: any AudioSystem
    @ObservationIgnored private let store: SettingsStore?
    @ObservationIgnored private var switcher: AutoSwitcher!
    @ObservationIgnored private var started = false

    init(audio: any AudioSystem = CoreAudioSystem()) {
        self.audio = audio
        menu = DeviceMenuModel(audio: audio)
        let store = try? SettingsStore.standard()
        self.store = store
        settings = Self.load(from: store)
        switcher = AutoSwitcher(audio: audio) { [weak self] in
            self?.settings.priorities ?? Priorities()
        }
        switcher.isPaused = { [weak self] in
            guard let self else { return true }
            return isPaused || !settings.autoSwitch
        }
        switcher.unavailable = { [weak self] in self?.unavailable ?? [] }
        switcher.ignored = { [weak self] in self?.settings.ignored ?? Priorities() }
        switcher.rules = { [weak self] in self?.settings.rules ?? [] }
        switcher.onApply = { [weak self] actions in
            guard let self else { return }
            for action in actions {
                log(action.role, action.uid, action.succeeded ? .steadio(action.cause) : .failed(action.cause))
            }
            notify(actions)
        }
        switcher.onObserve = { [weak self] sighting in
            let kind: ActivityLog.Entry.Kind = switch sighting.source {
            case .macOS: .macOS
            case .you: .you
            case .unknown: .unknown
            }
            self?.log(sighting.role, sighting.uid, kind)
        }
        switcher.onBackOff = { [weak self] role, until in
            guard let self else { return }
            log(role, nil, .backedOff(until: until))
            if settings.notifications {
                notifier.post(title: "Steadio stopped switching your \(role.label.lowercased())",
                              body: "Something kept switching it back, so Steadio leaves it alone until \(until.formatted(date: .omitted, time: .shortened)).")
            }
        }
        switcher.context = { [weak self] in self?.ruleContext.context ?? RuleContext() }
    }

    /// The menu's "Pause for 1 hour" switch.
    var pausedForAnHour: Bool {
        get { isPaused }
        set { newValue ? pause(for: .seconds(3600)) : resume() }
    }

    /// Stop switching for a while, e.g. to let macOS do its thing.
    func pause(for duration: Duration) {
        let seconds = Double(duration.components.seconds)
        pausedUntil = .now.addingTimeInterval(seconds)
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.resume()
        }
    }

    /// Switch again, and bring devices in line straight away.
    func resume() {
        resumeTask?.cancel()
        resumeTask = nil
        pausedUntil = nil
        switcher.applyNow()
    }

    private func log(_ role: DefaultRole, _ uid: String?, _ kind: ActivityLog.Entry.Kind) {
        let entry = ActivityLog.Entry(date: .now, role: role, deviceName: uid.map(name(of:)) ?? "", kind: kind)
        activity.add(entry)
        switchLog.notice("\(entry.title, privacy: .public) (\(entry.detail, privacy: .public)) [\(uid ?? "-", privacy: .public)]")
    }

    /// The first-run setup (S-62); also from the menu's Set Up card.
    func showWelcome() {
        welcome.show(state: self)
    }

    func windowOpened() {
        regularWindows += 1
        NSApp.setActivationPolicy(.regular)
    }

    func windowClosed() {
        regularWindows = max(0, regularWindows - 1)
        if regularWindows == 0 { NSApp.setActivationPolicy(.accessory) }
    }

    /// Whether the chosen shortcut couldn't be registered, usually because
    /// another app already uses it.
    private(set) var shortcutTaken = false

    /// (Re)register the cycle-outputs shortcut from the settings.
    private func registerShortcut() {
        hotKey = nil
        hotKey = HotKey(settings.cycleShortcut) { [weak self] in self?.cycleOutput() }
        shortcutTaken = settings.cycleShortcut != .off && hotKey == nil
    }

    /// Switch `role` to `device` because you chose it in Steadio (the menu
    /// or the shortcut): it's your pick, even if it lands while macOS is
    /// still moving things after a device change.
    /// Returns whether the switch worked.
    @discardableResult
    func pick(_ device: AudioDevice, for role: DefaultRole) -> Bool {
        guard menu.select(device, for: role) else { return false }
        switcher.notePick(role, uid: device.uid)
        return true
    }

    /// Switch to the next output, as if picked in the Sound menu: the
    /// switcher takes it as your pick.
    /// Returns the output it moved to; nil, with a beep from the keyboard
    /// shortcut, when there's nowhere to go.
    @discardableResult
    func cycleOutput(beepIfStuck: Bool = true) -> AudioDevice? {
        guard let next = OutputCycle.next(after: menu.defaults.output, devices: menu.devices,
                                          priorities: settings.priorities, ignored: settings.ignored),
              pick(next, for: .output) else {
            if beepIfStuck { NSSound.beep() }
            return nil
        }
        hud.show(next)
        return next
    }

    /// One notification for an apply, saying what and why (S-60).
    private func notify(_ actions: [AutoSwitcher.Action]) {
        guard settings.notifications, let notice = SwitchNotice(actions, name: name(of:)) else { return }
        notifier.post(title: notice.title, body: notice.body)
    }

    func clearActivity() {
        activity.clear()
    }

    /// A device's name, connected or last seen; the UID as a last resort.
    func name(of uid: String) -> String {
        menu.devices.first { $0.uid == uid }?.name ?? settings.deviceNames[uid] ?? uid
    }

    /// What the rules can see of the Mac, stored so the menu only redraws
    /// when it changes: not at every app launch, only when one a rule
    /// names starts or quits (S-66).
    private(set) var ruleState = RuleContext()

    private func updateRuleState() {
        let relevant = ruleContext.context.relevant(to: settings.rules)
        if relevant != ruleState { ruleState = relevant }
    }

    /// The menu's status line for `role`.
    func status(_ role: DefaultRole) -> RoleStatus {
        RoleStatus(role, devices: menu.devices, defaults: menu.defaults, priorities: settings.priorities,
                   paused: isPaused, enabled: settings.autoSwitch, manualPick: manualPicks[role],
                   backedOffUntil: switcher.isBackedOff(role) ? switcher.backedOff[role] : nil,
                   unavailable: unavailable, ignored: settings.ignored[role],
                   rules: settings.rules, context: ruleState,
                   standIn: switcher.standIns[role])
    }

    /// Start listening. Safe to call more than once.
    func start() {
        guard !started else { return }
        started = true
        menu.start()
        Task { await notifier.refresh() }
        registerShortcut()
        updater.start(state: self)
        // First run: the welcome, once the device list has loaded.
        if !settings.setUpDone {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                self?.showWelcome()
            }
        }
        // Before the switcher, so its first apply sees the rules' context.
        ruleContext.start { [weak self] in
            guard let self else { return }
            updateRuleState()
            guard !settings.rules.isEmpty else { return }
            switcher.contextChanged()
        }
        updateRuleState()
        switcher.start()
        batteries.start { [weak self] in
            self?.menu.devices.contains { $0.transport.isBluetooth } ?? false
        }
        // After sleep, devices may have come and gone.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.switcher.scheduleApply() }
        }
        // Closing the lid cuts off the built-in mic; opening it brings it
        // back. Either way the ranking may now point somewhere else.
        lidMonitor = LidMonitor { [weak self] closed in
            MainActor.assumeIsolated {
                guard let self, closed != self.lidClosed else { return }
                self.lidClosed = closed
                self.switcher.scheduleApply()
            }
        }
    }

    /// Apply the priorities now, right after the user edits them. Editing
    /// the ranking is a decision too, so it replaces any manual pick.
    func applyPriorities() {
        switcher.clearManualPick()
        switcher.applyNow()
    }

    /// Devices picked by hand, which win over the ranking (S-34).
    var manualPicks: [DefaultRole: String] { switcher.manualPicks }

    /// Start correcting `role` again after the flip-flop guard stopped.
    func retry(_ role: DefaultRole) {
        switcher.retry(role)
    }

    /// Drop the manual pick for `role` and go back to the ranking.
    func useRanking(for role: DefaultRole) {
        switcher.clearManualPick(role)
        switcher.applyNow()
    }

    private static func load(from store: SettingsStore?) -> Settings {
        guard let store else { return Settings() }
        do {
            return try store.load()
        } catch {
            // Keep the unreadable file for a bug report rather than
            // silently overwriting it, and start fresh.
            let broken = store.url.appendingPathExtension("broken")
            try? FileManager.default.removeItem(at: broken)
            try? FileManager.default.moveItem(at: store.url, to: broken)
            return Settings()
        }
    }

    private func save() {
        do {
            try store?.save(settings)
            settingsError = nil
        } catch {
            settingsError = "Couldn't save settings: \(error.localizedDescription)"
        }
    }
}
