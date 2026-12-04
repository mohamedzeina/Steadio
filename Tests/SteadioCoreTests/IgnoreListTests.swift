import Foundation
import Testing
@testable import SteadioCore

/// S-35: devices Steadio never chooses, and moves off if macOS does.
@Suite struct IgnoreListTests {
    private let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.monitorLeft]

    @Test func ignoredDeviceIsNeverChosen() {
        let plan = PolicyEngine.plan(devices: devices,
                                     priorities: Priorities(output: [Fixtures.monitorLeft.uid, Fixtures.speakers.uid]),
                                     ignored: Priorities(output: [Fixtures.monitorLeft.uid]))
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 1))
    }

    @Test func movesOffAnIgnoredDeviceMacOSPicked() {
        // Nothing ranked, but macOS moved output to the monitor.
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(),
                                     ignored: Priorities(output: [Fixtures.monitorLeft.uid]),
                                     current: DefaultDevices(output: Fixtures.monitorLeft.uid))
        #expect(plan.output == .fallback(uid: Fixtures.speakers.uid))
    }

    @Test func ignoringIsPerRole() {
        // A USB headset ignored as output can still be the mic.
        let headset = AudioDevice(uid: "usb-headset", name: "Headset", transport: .usb, inputChannels: 1, outputChannels: 2)
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, headset],
                                     priorities: Priorities(output: [headset.uid, Fixtures.speakers.uid], input: [headset.uid]),
                                     ignored: Priorities(output: [headset.uid]))
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 1))
        #expect(plan.input == .use(uid: headset.uid, rank: 0))
    }

    @Test func ignoringRemovesFromTheRanking() {
        var settings = Settings(priorities: Priorities(output: [Fixtures.monitorLeft.uid, Fixtures.speakers.uid]))
        settings.ignore(Fixtures.monitorLeft, for: .output)
        #expect(settings.priorities.output == [Fixtures.speakers.uid])
        #expect(settings.ignored.output == [Fixtures.monitorLeft.uid])
        #expect(settings.ignoredRows(.output, connected: []).map(\.name) == ["LG Monitor"])
    }

    @Test func rankingStopsIgnoring() {
        var settings = Settings(ignored: Priorities(output: [Fixtures.monitorLeft.uid]))
        settings.rank(Fixtures.monitorLeft, for: .output)
        #expect(settings.ignored.output.isEmpty)
        #expect(settings.priorities.output == [Fixtures.monitorLeft.uid])
        settings.ignore(Fixtures.monitorLeft, for: .output)
        settings.allow(Fixtures.monitorLeft.uid, for: .output)
        #expect(settings.ignored.output.isEmpty)
        #expect(settings.priorities.output.isEmpty)
    }

    @Test func ignoredListSurvivesSaving() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "steadio-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = SettingsStore(url: url)
        try store.save(Settings(ignored: Priorities(output: [Fixtures.monitorLeft.uid])))
        #expect(try store.load().ignored.output == [Fixtures.monitorLeft.uid])
    }

    @Test func olderFilesLoadWithNothingIgnored() throws {
        let json = #"{"priorities":{"output":[],"input":[],"systemOutput":[]},"deviceNames":{}}"#
        #expect(try JSONDecoder().decode(Settings.self, from: Data(json.utf8)).ignored == Priorities())
    }

    @MainActor
    @Test func switcherMovesOffAnIgnoredDevice() throws {
        let system = FakeAudioSystem(devices: devices, defaults: DefaultDevices(output: Fixtures.monitorLeft.uid))
        let switcher = AutoSwitcher(audio: system) { Priorities() }
        #expect(switcher.applyNow().isEmpty)
        switcher.ignored = { Priorities(output: [Fixtures.monitorLeft.uid]) }
        switcher.applyNow()
        #expect(try system.defaults().output == Fixtures.speakers.uid)
    }
}
