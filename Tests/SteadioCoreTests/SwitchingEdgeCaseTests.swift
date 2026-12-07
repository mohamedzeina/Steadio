import Foundation
import Testing
@testable import SteadioCore

/// Edge cases in the switching logic, found in a bug hunt before the
/// first release. Each test describes the bug it guards against.
@MainActor
@Suite struct SwitchingEdgeCaseTests {
    private let closedLid: Set<String> = [Fixtures.mic.uid]

    // MARK: Manual pick vs. the closed lid (S-34 × S-43)

    /// You picked the MacBook mic by hand. Closing the lid kills it, but
    /// the manual pick makes the switcher skip the input role entirely,
    /// so the dead mic stays in use even with a working USB mic around.
    @Test func closingTheLidOverridesAManualPickOfTheBuiltInMic() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.usbMic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(30)) {
            Priorities(input: [Fixtures.usbMic.uid, Fixtures.mic.uid])
        }
        var lidClosed = false
        switcher.unavailable = { [closedLid] in lidClosed ? closedLid : [] }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.simulateSystemSwitch(.input, to: Fixtures.mic.uid) // by hand
        try await waitForSettle(switcher, system)
        #expect(switcher.manualPicks[.input] == Fixtures.mic.uid)

        lidClosed = true
        switcher.scheduleApply() // what LidMonitor does in AppState
        try await waitForSettle(switcher, system)
        #expect(try system.defaults().input != Fixtures.mic.uid, "dead built-in mic left in use")
    }

    // MARK: applyNow while settling

    /// You plug in a monitor with speakers and you have a display rule.
    /// The display appearing calls `contextChanged()` (an immediate
    /// apply), which cancels the settle the device change started. macOS's
    /// own switch to the monitor lands just after, is no longer seen as
    /// macOS's, and becomes a "manual pick" that beats the rule.
    @Test func contextChangeDuringSettleDoesNotTurnMacOSSwitchIntoAManualPick() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid)
        )
        var context = RuleContext()
        let rule = Rule(condition: .displayConnected(id: "lg", name: "LG Monitor"), output: Fixtures.airPodsOut.uid)
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(200)) {
            Priorities(output: [Fixtures.speakers.uid])
        }
        switcher.rules = { [rule] }
        switcher.context = { context }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.monitorLeft) // the monitor's speakers appear
        try await waitUntil { switcher.handledEvents >= system.deliveredEvents }
        #expect(switcher.isSettling)
        context.displays = ["lg"]
        switcher.contextChanged() // the display appears too
        system.simulateSystemSwitch(.output, to: Fixtures.monitorLeft.uid) // macOS, a moment later
        try await waitForSettle(switcher, system)

        #expect(switcher.manualPicks[.output] == nil)
        #expect(try system.defaults().output == Fixtures.airPodsOut.uid, "rule should win, not macOS's switch")
    }

    /// Same mechanism with resume(): un-pausing calls applyNow, which
    /// cancels a settle in progress, so macOS's switch that follows
    /// becomes a manual pick and the AirPods mic sticks.
    @Test func applyNowDuringSettleKeepsTreatingMacOSSwitchesAsMacOS() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.usbMic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(200)) {
            Priorities(input: [Fixtures.usbMic.uid])
        }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.airPodsIn)
        try await waitUntil { switcher.handledEvents >= system.deliveredEvents }
        switcher.applyNow() // resume(), retry(), a settings edit…
        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid) // macOS
        try await waitForSettle(switcher, system)

        #expect(switcher.manualPicks[.input] == nil)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    // MARK: Stale `expected`

    /// Two applies before the first one's echo is handled (applyNow then
    /// contextChanged, or a lost CoreAudio callback) leave `expected` set
    /// forever: the second apply resets `known`, so the echo shows no
    /// change and never clears it. A later hand pick of that device is
    /// then swallowed as "Steadio's own switch": not logged, not a pick.
    @Test func aSecondApplyBeforeTheEchoDoesNotSwallowALaterHandPick() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.usbMic, Fixtures.airPodsIn],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(30)) {
            Priorities(input: [Fixtures.usbMic.uid, Fixtures.mic.uid])
        }
        var sightings: [AutoSwitcher.Sighting] = []
        switcher.onObserve = { sightings.append($0) }
        switcher.start()
        defer { switcher.stop() }
        switcher.applyNow() // switches the input to the USB mic
        switcher.applyNow() // e.g. contextChanged() in the same turn
        try await waitForSettle(switcher, system)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)

        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid) // by hand
        try await waitForSettle(switcher, system)
        system.simulateSystemSwitch(.input, to: Fixtures.usbMic.uid) // by hand, back again
        try await waitForSettle(switcher, system)

        #expect(sightings.map(\.uid) == [Fixtures.airPodsIn.uid, Fixtures.usbMic.uid])
        #expect(switcher.manualPicks[.input] == Fixtures.usbMic.uid)
    }

    // MARK: Alerts are never switched

    /// A built-in device that has both mics and speakers (one CoreAudio
    /// device) is marked unavailable as a whole with the lid closed, so
    /// the fallback moves output and alerts off it, though nothing ranks
    /// alerts and the speakers still work.
    @Test func lidClosedNeverMovesAlertsOrSpeakers() {
        let builtIn = AudioDevice(uid: "BuiltIn", name: "MacBook", transport: .builtIn, inputChannels: 1, outputChannels: 2)
        let devices = [builtIn, Fixtures.airPodsOut, Fixtures.airPodsIn]
        let current = DefaultDevices(output: builtIn.uid, input: builtIn.uid, systemOutput: builtIn.uid)
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(input: [builtIn.uid]),
                                     unavailable: Lid.unavailableWhenClosed(devices), current: current)
        #expect(plan.systemOutput == .noPriorities)
        #expect(plan.output == .noPriorities)
        #expect(plan.input == .fallback(uid: Fixtures.airPodsIn.uid))
    }

    @Test func handChangedAlertsAreNeverPicksOrCorrected() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid, systemOutput: Fixtures.speakers.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(30)) {
            Priorities(output: [Fixtures.speakers.uid], input: [Fixtures.mic.uid])
        }
        switcher.rules = { [Rule(condition: .appRunning(bundleID: "x", name: "X"), output: Fixtures.airPodsOut.uid)] }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)
        system.simulateSystemSwitch(.systemOutput, to: Fixtures.airPodsOut.uid)
        try await waitForSettle(switcher, system)
        switcher.applyNow()
        #expect(switcher.manualPicks[.systemOutput] == nil)
        #expect(!system.setDefaultCalls.contains { $0.role == .systemOutput })
    }

    // MARK: Flip-flop guard timer outlives stop()

    /// The back-off schedules an apply for when it ends, which isn't
    /// cancelled by stop() (or retry()), so a stopped switcher still
    /// switches audio later.
    @Test func stoppedSwitcherDoesNotSwitchWhenABackOffEnds() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.usbMic, Fixtures.airPodsIn],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid)
        )
        var flipFlop = AutoSwitcher.Guard()
        flipFlop.backOff = 0.2
        let switcher = AutoSwitcher(audio: system, flipFlop: flipFlop) { Priorities(input: [Fixtures.usbMic.uid]) }
        for _ in 0..<4 {
            system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid)
            switcher.applyNow()
        }
        #expect(switcher.isBackedOff(.input))
        switcher.stop()
        let calls = system.setDefaultCalls.count
        try await waitUntil(timeout: .milliseconds(800)) { system.setDefaultCalls.count > calls }
        #expect(system.setDefaultCalls.count == calls, "switched after stop()")
    }

    // MARK: Picks made in Steadio

    /// You pick the AirPods mic in Steadio's menu right after they
    /// connect, while the switcher is still settling. Without being told,
    /// the switcher would take the change for macOS's and undo it.
    @Test func aPickInSteadioWhileSettlingIsKept() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(200)) {
            Priorities(input: [Fixtures.mic.uid])
        }
        var sightings: [AutoSwitcher.Sighting] = []
        switcher.onObserve = { sightings.append($0) }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.airPodsIn)
        try await waitUntil { switcher.handledEvents >= system.deliveredEvents }
        #expect(switcher.isSettling)
        try system.setDefault(.input, to: Fixtures.airPodsIn.uid) // what the menu does
        switcher.notePick(.input, uid: Fixtures.airPodsIn.uid)
        try await waitForSettle(switcher, system)

        #expect(switcher.manualPicks[.input] == Fixtures.airPodsIn.uid)
        #expect(try system.defaults().input == Fixtures.airPodsIn.uid)
        #expect(sightings == [.init(role: .input, uid: Fixtures.airPodsIn.uid, source: .you)])
    }

    // MARK: Flaky reconnects aren't a fight

    /// AirPods that drop and reconnect several times a minute: macOS moves
    /// the mic to them each time and Steadio moves it back. That's
    /// routine, not something fighting Steadio, so no back-off.
    @Test func reconnectingAirPodsDontTriggerTheBackOff() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.usbMic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(30)) {
            Priorities(input: [Fixtures.usbMic.uid])
        }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        for _ in 0..<6 {
            system.connect(Fixtures.airPodsIn)
            system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid)
            try await waitForSettle(switcher, system)
            #expect(try system.defaults().input == Fixtures.usbMic.uid)
            system.disconnect(Fixtures.airPodsIn.uid)
            try await waitForSettle(switcher, system)
        }
        #expect(!switcher.isBackedOff(.input))
    }

    // MARK: Stand-ins in the menu

    /// The output in use is ignored and nothing ranked is connected, so
    /// Steadio moves to a stand-in. The menu says so, and names the device
    /// it moved off, rather than "macOS's choice".
    @Test func statusNamesTheDeviceAStandInReplaced() throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.monitorLeft],
            defaults: DefaultDevices(output: Fixtures.monitorLeft.uid, input: Fixtures.mic.uid)
        )
        let priorities = Priorities(output: [Fixtures.airPodsOut.uid])
        let switcher = AutoSwitcher(audio: system) { priorities }
        switcher.ignored = { Priorities(output: [Fixtures.monitorLeft.uid]) }
        #expect(switcher.applyNow().first?.cause == .fallback)
        let standIn = try #require(switcher.standIns[.output])
        #expect(standIn == .init(uid: Fixtures.speakers.uid, replaced: Fixtures.monitorLeft.uid))

        let status = RoleStatus(.output, devices: try system.devices(), defaults: try system.defaults(),
                                priorities: priorities, paused: false, ignored: [Fixtures.monitorLeft.uid],
                                standIn: standIn)
        #expect(status.reason == .standIn(movedOff: "LG Monitor"))
        #expect(status.detail == "Stand-in · moved off LG Monitor")
    }

    /// Lid closed, nothing ranked for input: Steadio moves off the dead
    /// mic, and the menu says so.
    @Test func statusSaysStandInAfterTheLidWithNothingRanked() throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsIn],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid)
        )
        let switcher = AutoSwitcher(audio: system) { Priorities() }
        switcher.unavailable = { [closedLid] in closedLid }
        switcher.applyNow()
        #expect(try system.defaults().input == Fixtures.airPodsIn.uid)
        let status = RoleStatus(.input, devices: try system.devices(), defaults: try system.defaults(),
                                priorities: Priorities(), paused: false, unavailable: closedLid,
                                standIn: switcher.standIns[.input])
        #expect(status.reason == .standIn(movedOff: "MacBook Pro Microphone"))
    }

    /// Once something else is in use, the stand-in is over.
    @Test func aStandInEndsWhenSomethingElseIsUsed() async throws {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, Fixtures.monitorLeft, Fixtures.monitorRight],
            defaults: DefaultDevices(output: Fixtures.monitorLeft.uid, input: Fixtures.mic.uid)
        )
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(30)) { Priorities(output: [Fixtures.airPodsOut.uid]) }
        switcher.ignored = { Priorities(output: [Fixtures.monitorLeft.uid]) }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)
        #expect(switcher.standIns[.output]?.uid == Fixtures.speakers.uid)

        system.simulateSystemSwitch(.output, to: Fixtures.monitorRight.uid) // by hand
        try await waitForSettle(switcher, system)
        #expect(switcher.standIns[.output] == nil)
    }

    // MARK: Devices macOS won't take as a default

    /// Some devices have output channels but macOS won't make them the
    /// default. Ranked first, they're skipped, not set and failed.
    @Test func devicesThatCantBeDefaultAreSkipped() {
        let sink = AudioDevice(uid: "sink", name: "Capture Sink", transport: .virtual, inputChannels: 0, outputChannels: 2,
                               notDefaultFor: [.output, .systemOutput])
        let devices = [sink, Fixtures.speakers, Fixtures.mic]
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(output: [sink.uid, Fixtures.speakers.uid]))
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 1))
        #expect(OutputCycle.next(after: Fixtures.speakers.uid, devices: devices, priorities: Priorities(), ignored: Priorities()) != sink)
        #expect((try? findDevice("Capture", in: devices, for: .output).get()) == nil)
    }
}
