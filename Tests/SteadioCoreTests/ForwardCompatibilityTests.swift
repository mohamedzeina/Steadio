import Foundation
import Testing
@testable import SteadioCore

/// Found in a bug hunt before the first release: settings written by a
/// newer Steadio, notification wording, matching and battery parsing.
@Suite struct ForwardCompatibilityTests {
    private func decode(_ json: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    // MARK: Settings from a newer Steadio

    /// A newer version adds a menu bar icon style. An older app reading
    /// that file should fall back to the default for that one key, not
    /// fail the whole file (AppState then moves it to .broken and starts
    /// from scratch, losing rankings, rules and ignores).
    @Test func unknownMenuBarIconFromNewerVersionKeepsTheRest() throws {
        let settings = try decode("""
        {"priorities":{"output":["A"],"input":["B"],"systemOutput":[]},
         "menuBarIcon":"somethingNew","setUpDone":true}
        """)
        #expect(settings.priorities.output == ["A"])
        #expect(settings.menuBarIcon == .steadio)
    }

    @Test func unknownShortcutFromNewerVersionKeepsTheRest() throws {
        let settings = try decode("""
        {"priorities":{"output":["A"],"input":[],"systemOutput":[]},
         "cycleShortcut":"controlOptionS"}
        """)
        #expect(settings.priorities.output == ["A"])
        #expect(settings.cycleShortcut == .off)
    }

    /// A newer version adds a rule condition (e.g. the skipped Wi-Fi one,
    /// S-54). The older app should drop that rule, not every setting.
    @Test func unknownRuleConditionFromNewerVersionKeepsTheRest() throws {
        let settings = try decode("""
        {"priorities":{"output":["A"],"input":[],"systemOutput":[]},
         "rules":[
           {"id":"8F7E2D3C-1A2B-4C5D-9E8F-0123456789AB","isEnabled":true,
            "condition":{"appRunning":{"bundleID":"us.zoom.xos","name":"zoom.us"}},"input":"B"},
           {"id":"9F7E2D3C-1A2B-4C5D-9E8F-0123456789AB","isEnabled":true,
            "condition":{"wifiConnected":{"ssid":"Office"}},"output":"A"}
         ]}
        """)
        #expect(settings.priorities.output == ["A"])
        #expect(settings.rules.count == 1)
    }

    /// Priorities from a newer version that drops or adds a role key
    /// (synthesized Codable needs all three arrays).
    @Test func prioritiesMissingARoleKeyKeepsTheOthers() throws {
        let settings = try decode("""
        {"priorities":{"output":["A"],"input":["B"]}}
        """)
        #expect(settings.priorities.output == ["A"])
        #expect(settings.priorities.input == ["B"])
    }

    /// End to end through the store: a newer file must still load.
    @Test func storeLoadsFileFromNewerVersion() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "steadio-hunt-\(UUID().uuidString)/settings.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = SettingsStore(url: url)
        try store.save(Settings(priorities: Priorities(output: ["A"]), setUpDone: true))
        var text = try String(contentsOf: url, encoding: .utf8)
        text = text.replacingOccurrences(of: "\"steadio\"", with: "\"futureStyle\"")
        try text.write(to: url, atomically: true, encoding: .utf8)
        let loaded = try? store.load()
        #expect(loaded?.priorities.output == ["A"])
    }

    // MARK: Notification wording

    /// Rule summaries come from app names; many start with a lowercase
    /// letter on purpose ("iPhone Mirroring", "iTerm", "zoom.us").
    @Test func ruleNoticeKeepsAppNameCasing() throws {
        let actions = [AutoSwitcher.Action(role: .input, uid: "B", rank: -1, succeeded: true,
                                           cause: .rule(summary: "iPhone Mirroring is running"))]
        let notice = try #require(SwitchNotice(actions, name: { _ in "Yeti" }))
        #expect(notice.body == "iPhone Mirroring is running, so your rule applies.")
    }

    // MARK: Device matching

    /// Two devices with the same name that only partly match: the error
    /// lists two identical names, so the user can't tell them apart (the
    /// exact-name branch lists UIDs instead, which can be used).
    @Test func ambiguousPartialMatchListsDistinguishableCandidates() {
        let a = AudioDevice(uid: "hdmi-1", name: "LG Monitor", transport: .hdmi, inputChannels: 0, outputChannels: 2)
        let b = AudioDevice(uid: "hdmi-2", name: "LG Monitor", transport: .displayPort, inputChannels: 0, outputChannels: 2)
        guard case let .failure(.ambiguous(_, candidates)) = findDevice("LG", in: [a, b], for: .output) else {
            Issue.record("expected ambiguous"); return
        }
        #expect(Set(candidates).count == 2)
    }

    // MARK: Battery parsing (covered edge cases)

    @Test func batteryParsesSpacedPercentAndLowercaseAddress() {
        let json = """
        {"SPBluetoothDataType":[{"device_connected":[
          {"Sony WH-1000XM5":{"device_address":"ac:80:0a:11:22:33","device_batteryLevelMain":"80 %"}}
        ],"device_not_connected":[
          {"Old":{"device_address":"AC:80:0A:44:55:66","device_batteryLevelMain":"50%"}}
        ]}]}
        """
        let levels = BluetoothBattery.parse(Data(json.utf8))
        #expect(levels == ["AC800A112233": BatteryLevels(main: 80)])
        let sony = AudioDevice(uid: "AC-80-0A-11-22-33:output", name: "Sony", transport: .bluetooth, inputChannels: 0, outputChannels: 2)
        #expect(BluetoothBattery.address(of: sony) == "AC800A112233")
        #expect(BluetoothBattery.parse(Data()) == [:])
    }
}
