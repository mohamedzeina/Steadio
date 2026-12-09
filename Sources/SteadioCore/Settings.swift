import Foundation

/// What the menu bar shows.
public enum MenuBarIconStyle: String, Sendable, Codable, CaseIterable {
    /// Steadio's own knob. The default: macOS already shows its own
    /// icon for AirPods, so picturing the device would duplicate it.
    case steadio
    /// A picture of the current output: AirPods, headphones, a display…
    case currentOutput
}

/// The keyboard shortcut that cycles outputs (S-61), from a few presets.
public enum CycleShortcut: String, Sendable, Codable, CaseIterable {
    case off
    case controlOptionO
    case controlOptionCommandO

    /// "⌃⌥O"
    public var label: String {
        switch self {
        case .off: "Off"
        case .controlOptionO: "⌃⌥O"
        case .controlOptionCommandO: "⌃⌥⌘O"
        }
    }
}

/// Everything Steadio remembers between launches.
public struct Settings: Sendable, Equatable, Codable {
    public var priorities: Priorities
    /// The last name seen for each ranked device, so a device that's
    /// offline can still be shown by name rather than by UID.
    public var deviceNames: [String: String]
    public var menuBarIcon: MenuBarIconStyle
    /// Off: Steadio keeps your rankings but doesn't act on them.
    public var autoSwitch: Bool
    /// Devices never chosen automatically, per role (S-35). If macOS
    /// switches to one, Steadio moves off it again.
    public var ignored: Priorities
    /// Checked before the ranking, in order (M5).
    public var rules: [Rule]
    /// Post a notification when Steadio switches a device (S-60).
    public var notifications: Bool
    public var cycleShortcut: CycleShortcut
    /// The first-run setup has been finished or skipped (S-62).
    public var setUpDone: Bool

    public init(
        priorities: Priorities = Priorities(),
        deviceNames: [String: String] = [:],
        menuBarIcon: MenuBarIconStyle = .steadio,
        autoSwitch: Bool = true,
        ignored: Priorities = Priorities(),
        rules: [Rule] = [],
        notifications: Bool = false,
        cycleShortcut: CycleShortcut = .off,
        setUpDone: Bool = false
    ) {
        self.priorities = priorities
        self.deviceNames = deviceNames
        self.menuBarIcon = menuBarIcon
        self.autoSwitch = autoSwitch
        self.ignored = ignored
        self.rules = rules
        self.notifications = notifications
        self.cycleShortcut = cycleShortcut
        self.setUpDone = setUpDone
    }

    /// Settings saved by an older Steadio lack newer keys; those take
    /// their defaults instead of failing the whole file. Settings saved by
    /// a newer one can hold values this version doesn't know (an icon
    /// style, a shortcut, a kind of rule): those fall back or are dropped,
    /// and everything else is kept.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Settings()
        priorities = try container.decodeIfPresent(Priorities.self, forKey: .priorities) ?? defaults.priorities
        deviceNames = try container.decodeIfPresent([String: String].self, forKey: .deviceNames) ?? defaults.deviceNames
        menuBarIcon = (try? container.decodeIfPresent(MenuBarIconStyle.self, forKey: .menuBarIcon)) ?? defaults.menuBarIcon
        autoSwitch = try container.decodeIfPresent(Bool.self, forKey: .autoSwitch) ?? defaults.autoSwitch
        ignored = try container.decodeIfPresent(Priorities.self, forKey: .ignored) ?? defaults.ignored
        rules = try container.decodeIfPresent([Lossy<Rule>].self, forKey: .rules)?.compactMap(\.value) ?? defaults.rules
        notifications = try container.decodeIfPresent(Bool.self, forKey: .notifications) ?? defaults.notifications
        cycleShortcut = (try? container.decodeIfPresent(CycleShortcut.self, forKey: .cycleShortcut)) ?? defaults.cycleShortcut
        // Anyone who saved settings before setup existed has used Steadio
        // already, so they don't get the welcome.
        setUpDone = try container.decodeIfPresent(Bool.self, forKey: .setUpDone) ?? true
    }

    /// Never choose `device` for `role` automatically. It leaves the
    /// ranking, since a device can't be both.
    public mutating func ignore(_ device: AudioDevice, for role: DefaultRole) {
        noteNames(of: [device])
        priorities.remove(device.uid, from: role)
        ignored.append(device.uid, for: role)
    }

    /// Let Steadio choose `uid` for `role` again (it still needs ranking).
    public mutating func allow(_ uid: String, for role: DefaultRole) {
        ignored.remove(uid, from: role)
    }

    /// Rank `device` for `role`, which also stops ignoring it.
    public mutating func rank(_ device: AudioDevice, for role: DefaultRole) {
        noteNames(of: [device])
        ignored.remove(device.uid, from: role)
        priorities.append(device.uid, for: role)
    }

    /// Whether the rule with `id` is on, as one value a toggle can bind
    /// to. Setting it for a rule that's gone does nothing.
    public subscript(ruleEnabled id: Rule.ID) -> Bool {
        get { rules.first { $0.id == id }?.isEnabled ?? false }
        set {
            guard let i = rules.firstIndex(where: { $0.id == id }) else { return }
            rules[i].isEnabled = newValue
        }
    }

    /// The ignored devices for `role` as rows for the UI.
    public func ignoredRows(_ role: DefaultRole, connected: [AudioDevice]) -> [RankedDevice] {
        let online = Dictionary(connected.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        return ignored[role].map { uid in
            RankedDevice(uid: uid, name: online[uid]?.name ?? deviceNames[uid] ?? uid,
                         isConnected: online[uid]?.supports(role.direction) ?? false)
        }
    }

    /// Remember the current names of connected devices.
    public mutating func noteNames(of devices: [AudioDevice]) {
        for device in devices { deviceNames[device.uid] = device.name }
    }

    /// The priority list for `role` as rows for the UI: every ranked
    /// device, connected or not, in rank order.
    public func ranked(_ role: DefaultRole, connected: [AudioDevice]) -> [RankedDevice] {
        let online = Dictionary(connected.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        return priorities[role].map { uid in
            RankedDevice(
                uid: uid,
                name: online[uid]?.name ?? deviceNames[uid] ?? uid,
                isConnected: online[uid]?.supports(role.direction) ?? false
            )
        }
    }
}

/// One row of a priority list.
public struct RankedDevice: Sendable, Equatable, Identifiable {
    public let uid: String
    public let name: String
    public let isConnected: Bool
    public var id: String { uid }
}

extension Priorities {
    /// Put `uid` at the top of `role`'s list, adding it if it's new.
    public mutating func moveToTop(_ uid: String, for role: DefaultRole) {
        self[role].removeAll { $0 == uid }
        self[role].insert(uid, at: 0)
    }

    /// Add `uid` at the bottom of `role`'s list unless it's already there.
    public mutating func append(_ uid: String, for role: DefaultRole) {
        guard !self[role].contains(uid) else { return }
        self[role].append(uid)
    }

    public mutating func remove(_ uid: String, from role: DefaultRole) {
        self[role].removeAll { $0 == uid }
    }

    /// Move rows the way SwiftUI's `onMove` reports it: the indices being
    /// dragged, and the index they're dropped before.
    public mutating func move(_ role: DefaultRole, fromOffsets source: IndexSet, toOffset destination: Int) {
        var list = self[role]
        let moving = source.sorted().filter { list.indices.contains($0) }.map { list[$0] }
        let shift = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) where list.indices.contains(index) {
            list.remove(at: index)
        }
        let target = min(max(destination - shift, 0), list.count)
        list.insert(contentsOf: moving, at: target)
        self[role] = list
    }
}

/// Loads and saves `Settings` as JSON.
public struct SettingsStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `~/Library/Application Support/Steadio/settings.json`, or the file
    /// named by `STEADIO_SETTINGS` (for trying things without touching
    /// your own settings).
    public static func standard() throws -> SettingsStore {
        if let path = ProcessInfo.processInfo.environment["STEADIO_SETTINGS"], !path.isEmpty {
            return SettingsStore(url: URL(filePath: path))
        }
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return SettingsStore(url: support.appending(path: "Steadio/settings.json"))
    }

    /// The saved settings, or defaults if nothing has been saved yet.
    public func load() throws -> Settings {
        guard FileManager.default.fileExists(atPath: url.path) else { return Settings() }
        return try JSONDecoder().decode(Settings.self, from: Data(contentsOf: url))
    }

    /// Write atomically, so a crash mid-save never leaves a broken file.
    public func save(_ settings: Settings) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: url, options: .atomic)
    }
}

/// Decodes a value if it can and gives nil otherwise, so one entry a
/// newer Steadio wrote doesn't fail the whole list.
private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
