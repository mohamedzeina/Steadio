import Foundation
import Testing
@testable import SteadioCore

@Suite struct ActivityLogTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func newestFirstAndCapped() {
        var log = ActivityLog(limit: 2)
        for name in ["A", "B", "C"] {
            log.add(.init(date: date, role: .output, deviceName: name, kind: .macOS))
        }
        #expect(log.entries.map(\.deviceName) == ["C", "B"])
    }

    @Test func describesWhoAndWhy() {
        let ranked = ActivityLog.Entry(date: date, role: .output, deviceName: "AirPods Pro", kind: .steadio(.ranking(rank: 0)))
        #expect(ranked.title == "Output → AirPods Pro")
        #expect(ranked.detail == "Steadio · top of your ranking")
        let rule = ActivityLog.Entry(date: date, role: .input, deviceName: "AirPods Pro", kind: .steadio(.rule(summary: "Zoom is running")))
        #expect(rule.detail == "Steadio · rule: Zoom is running")
        #expect(ActivityLog.Entry(date: date, role: .input, deviceName: "Mic", kind: .you).detail.hasPrefix("You"))
        #expect(ActivityLog.Entry(date: date, role: .systemOutput, deviceName: "X", kind: .macOS).title == "Alerts → X")
    }

    @Test func textIsOldestFirst() {
        var log = ActivityLog()
        log.add(.init(date: date, role: .output, deviceName: "AirPods Pro", kind: .macOS))
        log.add(.init(date: date.addingTimeInterval(2), role: .output, deviceName: "Speakers", kind: .steadio(.ranking(rank: 0))))
        let lines = log.text(timeZone: TimeZone(identifier: "UTC")!).split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("2027-01-15T08:00:00.000Z  Output → AirPods Pro  (macOS)"))
        #expect(lines[1].contains("Speakers  (Steadio · top of your ranking)"))
    }
}

@MainActor
@Suite struct SwitcherReportingTests {
    @Test func reportsWhatMacOSAndYouDid() async throws {
        let system = FakeAudioSystem(devices: [Fixtures.speakers, Fixtures.mic],
                                     defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid))
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(300)) {
            Priorities(output: [Fixtures.speakers.uid], input: [Fixtures.mic.uid])
        }
        var seen: [AutoSwitcher.Sighting] = []
        switcher.onObserve = { seen.append($0) }
        switcher.start()
        try await Task.sleep(for: .milliseconds(300))

        // AirPods connect and macOS moves output there while settling.
        // The two events queue in order, so the switch always lands
        // inside the settle window, however slow the machine.
        system.connect(Fixtures.airPodsOut)
        system.simulateSystemSwitch(.output, to: Fixtures.airPodsOut.uid)
        try await waitUntil { !seen.isEmpty }
        #expect(seen.first == .init(role: .output, uid: Fixtures.airPodsOut.uid, source: .macOS))

        // Once settled, Steadio puts the speakers back...
        try await waitUntil { (try? system.defaults().output) == Fixtures.speakers.uid }
        #expect(try system.defaults().output == Fixtures.speakers.uid)

        // ...and a later, quiet change is yours.
        system.simulateSystemSwitch(.output, to: Fixtures.airPodsOut.uid)
        try await waitUntil { seen.last?.source == .you }
        #expect(seen.last == .init(role: .output, uid: Fixtures.airPodsOut.uid, source: .you))
        switcher.stop()
    }

    @Test func actionsSayWhichRule() {
        let system = FakeAudioSystem(devices: [Fixtures.speakers, Fixtures.airPodsOut], defaults: DefaultDevices(output: Fixtures.speakers.uid))
        let switcher = AutoSwitcher(audio: system) { Priorities() }
        let rule = Rule(condition: .appRunning(bundleID: "z", name: "Zoom"), output: Fixtures.airPodsOut.uid)
        switcher.rules = { [rule] }
        switcher.context = { RuleContext(runningApps: ["z"]) }
        #expect(switcher.applyNow().first?.cause == .rule(summary: "Zoom is running"))
    }
}
