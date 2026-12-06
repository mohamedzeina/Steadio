import Testing
@testable import SteadioCore

@MainActor
@Suite struct AutoSwitcherTests {
    /// Speakers and the built-in mic, with priorities that prefer the
    /// AirPods for listening and the USB mic for talking.
    private func setUp(settle: Duration = .milliseconds(30)) -> (AutoSwitcher, FakeAudioSystem) {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid, systemOutput: Fixtures.speakers.uid)
        )
        let priorities = Priorities(
            output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid],
            input: [Fixtures.usbMic.uid, Fixtures.mic.uid]
        )
        return (AutoSwitcher(audio: system, settle: settle) { priorities }, system)
    }

    @Test func applyNowDoesNothingWhenAlreadyRight() {
        let (switcher, system) = setUp()
        #expect(switcher.applyNow().isEmpty)
        #expect(system.setDefaultCalls.isEmpty)
    }

    @Test func applyNowSwitchesToTheTopDevice() throws {
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        let actions = switcher.applyNow()
        #expect(actions == [.init(role: .input, uid: Fixtures.usbMic.uid, rank: 0, succeeded: true, from: Fixtures.mic.uid)])
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func airPodsConnectingEndsWithThePinnedMic() async throws {
        // The core scenario: macOS moves everything to the AirPods; the
        // switcher keeps the AirPods for output but restores the mic.
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        _ = switcher.applyNow()
        switcher.start()
        defer { switcher.stop() }

        system.connect(Fixtures.airPodsIn)
        system.connect(Fixtures.airPodsOut)
        system.simulateSystemSwitch(.output, to: Fixtures.airPodsOut.uid)
        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid)
        system.simulateSystemSwitch(.systemOutput, to: Fixtures.airPodsOut.uid)
        try await waitForSettle(switcher, system)

        let now = try system.defaults()
        #expect(now.output == Fixtures.airPodsOut.uid)
        #expect(now.input == Fixtures.usbMic.uid)
        // Alerts have no priorities, so macOS's choice stands.
        #expect(now.systemOutput == Fixtures.airPodsOut.uid)
    }

    @Test func aBurstAppliesOnce() async throws {
        let (switcher, system) = setUp()
        var applies = 0
        switcher.onApply = { _ in applies += 1 }
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system) // let the launch apply pass

        system.connect(Fixtures.usbMic)
        system.connect(Fixtures.airPodsOut)
        system.simulateSystemSwitch(.output, to: Fixtures.speakers.uid)
        try await waitForSettle(switcher, system)

        #expect(applies == 1)
        #expect(switcher.lastActions.map(\.role) == [.output, .input])
    }

    @Test func waitsForMacOSToFinishSwitching() async throws {
        // macOS's switch lands after the device appears. Applying before
        // it would be overridden; the switcher must apply after it.
        let (switcher, system) = setUp(settle: .milliseconds(500))
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.usbMic)
        try await waitUntil { switcher.handledEvents >= system.deliveredEvents }
        // The connect is in and the switcher is settling; macOS switches now.
        #expect(switcher.isSettling)
        system.simulateSystemSwitch(.input, to: Fixtures.mic.uid)
        try await waitForSettle(switcher, system)

        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func manualPickSurvivesOtherDeviceChanges() async throws {
        // You pick the built-in mic by hand; then a USB mic (ranked first)
        // is plugged in. Your pick stands until its device goes away.
        let (switcher, system) = setUp()
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.usbMic)
        try await waitForSettle(switcher, system)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)

        system.simulateSystemSwitch(.input, to: Fixtures.mic.uid) // by hand
        try await waitForSettle(switcher, system)
        #expect(switcher.manualPicks[.input] == Fixtures.mic.uid)

        system.connect(Fixtures.airPodsOut) // something else changes
        try await waitForSettle(switcher, system)
        #expect(try system.defaults().input == Fixtures.mic.uid)
        #expect(try system.defaults().output == Fixtures.airPodsOut.uid) // output still follows ranking
    }

    @Test func manualPickEndsWhenItsDeviceDisconnects() async throws {
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        system.connect(Fixtures.airPodsIn)
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid) // by hand
        try await waitForSettle(switcher, system)
        #expect(switcher.manualPicks[.input] == Fixtures.airPodsIn.uid)

        system.disconnect(Fixtures.airPodsIn.uid)
        try await waitForSettle(switcher, system)
        #expect(switcher.manualPicks[.input] == nil)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func ownSwitchesAreNotManualPicks() async throws {
        let (switcher, system) = setUp()
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)
        system.connect(Fixtures.usbMic)
        try await waitForSettle(switcher, system) // Steadio switches the input itself
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
        #expect(switcher.manualPicks.isEmpty)
    }

    @Test func macOSSwitchAfterConnectIsNotAManualPick() async throws {
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.connect(Fixtures.airPodsIn)
        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid) // macOS, while settling
        try await waitForSettle(switcher, system)
        #expect(switcher.manualPicks.isEmpty)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func clearingAManualPickAppliesTheRankingAgain() async throws {
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)
        system.simulateSystemSwitch(.input, to: Fixtures.mic.uid)
        try await waitForSettle(switcher, system)

        switcher.clearManualPick(.input)
        switcher.applyNow()
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func leavesALoneDefaultChangeAlone() async throws {
        // The user picking the built-in mic in Control Center is not a
        // device change, so it isn't undone.
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        _ = switcher.applyNow()
        switcher.start()
        defer { switcher.stop() }
        try await waitForSettle(switcher, system)

        system.simulateSystemSwitch(.input, to: Fixtures.mic.uid)
        try await waitForSettle(switcher, system)
        #expect(try system.defaults().input == Fixtures.mic.uid)
    }

    @Test func noPrioritiesMeansNoSwitching() async throws {
        let system = FakeAudioSystem(devices: [Fixtures.speakers, Fixtures.mic], defaults: DefaultDevices(output: Fixtures.speakers.uid))
        let switcher = AutoSwitcher(audio: system, settle: .milliseconds(10)) { Priorities() }
        switcher.start()
        defer { switcher.stop() }
        system.connect(Fixtures.airPodsOut)
        system.simulateSystemSwitch(.output, to: Fixtures.airPodsOut.uid)
        try await waitForSettle(switcher, system)
        #expect(system.setDefaultCalls.isEmpty)
    }

    @Test func pausedSwitchesNothing() throws {
        let (switcher, system) = setUp()
        system.connect(Fixtures.usbMic)
        var paused = true
        switcher.isPaused = { paused }
        #expect(switcher.applyNow().isEmpty)
        #expect(try system.defaults().input == Fixtures.mic.uid)
        paused = false
        #expect(switcher.applyNow().map(\.uid) == [Fixtures.usbMic.uid])
    }

    @Test func failedSwitchIsReported() {
        // A ranked device that vanishes between planning and switching.
        let (_, system) = setUp()
        system.connect(Fixtures.usbMic)
        let flaky = FlakyAudioSystem(wrapping: system, failing: Fixtures.usbMic.uid)
        let switcher = AutoSwitcher(audio: flaky) { Priorities(input: [Fixtures.usbMic.uid]) }
        #expect(switcher.applyNow() == [.init(role: .input, uid: Fixtures.usbMic.uid, rank: 0, succeeded: false, from: Fixtures.mic.uid)])
    }
}

/// Passes everything through, but refuses to switch to one device.
private final class FlakyAudioSystem: AudioSystem, @unchecked Sendable {
    let inner: FakeAudioSystem
    let failing: String
    init(wrapping inner: FakeAudioSystem, failing: String) {
        self.inner = inner
        self.failing = failing
    }
    func devices() throws -> [AudioDevice] { try inner.devices() }
    func defaults() throws -> DefaultDevices { try inner.defaults() }
    func setDefault(_ role: DefaultRole, to uid: String) throws {
        if uid == failing { throw AudioSystemError.coreAudio(operation: "switch", status: -1) }
        try inner.setDefault(role, to: uid)
    }
    func events() -> AsyncStream<AudioSystemEvent> { inner.events() }
}
