import Testing
@testable import SteadioCore

/// S-43: with the lid closed the built-in mic is connected but dead, so
/// Steadio skips it and, if need be, falls back to another mic.
@Suite struct LidFallbackTests {
    private let closedLid: Set<String> = [Fixtures.mic.uid]
    private let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut, Fixtures.airPodsIn]

    @Test func lidClosedTakesOnlyTheBuiltInMic() {
        #expect(Lid.unavailableWhenClosed(Fixtures.all) == [Fixtures.mic.uid])
    }

    @Test func skipsAnUnavailableDeviceForTheNextRanked() {
        let plan = PolicyEngine.plan(devices: devices,
                                     priorities: Priorities(input: [Fixtures.mic.uid, Fixtures.airPodsIn.uid]),
                                     unavailable: closedLid)
        #expect(plan.input == .use(uid: Fixtures.airPodsIn.uid, rank: 1))
    }

    @Test func speakersStillWorkWithTheLidClosed() {
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(output: [Fixtures.speakers.uid]),
                                     unavailable: closedLid)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
    }

    @Test func fallsBackWhenTheDeviceInUseIsDead() {
        // Only the MacBook mic is ranked, and it's still the default.
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(input: [Fixtures.mic.uid]),
                                     unavailable: closedLid, current: DefaultDevices(input: Fixtures.mic.uid))
        #expect(plan.input == .fallback(uid: Fixtures.airPodsIn.uid))
        #expect(plan.changes(from: DefaultDevices(input: Fixtures.mic.uid)).map(\.uid) == [Fixtures.airPodsIn.uid])
    }

    @Test func leavesMacOSsChoiceWhenItWorks() {
        // macOS already moved the input to the AirPods: nothing to do.
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(input: [Fixtures.mic.uid]),
                                     unavailable: closedLid, current: DefaultDevices(input: Fixtures.airPodsIn.uid))
        #expect(plan.input == .noRankedDeviceConnected)
    }

    @Test func fallbackAlsoAppliesWithNothingRanked() {
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(),
                                     unavailable: closedLid, current: DefaultDevices(input: Fixtures.mic.uid))
        #expect(plan.input == .fallback(uid: Fixtures.airPodsIn.uid))
    }

    @Test func noFallbackWithoutAnotherMic() {
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.mic], priorities: Priorities(input: [Fixtures.mic.uid]),
                                     unavailable: closedLid, current: DefaultDevices(input: Fixtures.mic.uid))
        #expect(plan.input == .noRankedDeviceConnected)
    }

    @Test func fallbackPrefersHardwareOverVirtual() {
        let loopback = AudioDevice(uid: "loop", name: "Loopback", transport: .virtual, inputChannels: 2, outputChannels: 2)
        #expect(PolicyEngine.fallback(.input, devices: [loopback, Fixtures.usbMic]) == Fixtures.usbMic.uid)
        #expect(PolicyEngine.fallback(.input, devices: [loopback]) == loopback.uid)
        let iPhone = AudioDevice(uid: "phone", name: "iPhone Microphone", transport: .continuityCamera, inputChannels: 1, outputChannels: 0)
        #expect(PolicyEngine.fallback(.input, devices: [iPhone, loopback, Fixtures.airPodsIn]) == Fixtures.airPodsIn.uid)
        #expect(PolicyEngine.fallback(.input, devices: [loopback, iPhone]) == iPhone.uid)
    }

    @Test func statusSaysStandIn() {
        let s = RoleStatus(.input, devices: devices, defaults: DefaultDevices(input: Fixtures.airPodsIn.uid),
                           priorities: Priorities(input: [Fixtures.mic.uid]), paused: false, unavailable: closedLid)
        #expect(s.reason == .fallback)
    }

    @Test func statusRanksPastTheClosedLid() {
        let s = RoleStatus(.input, devices: devices, defaults: DefaultDevices(input: Fixtures.airPodsIn.uid),
                           priorities: Priorities(input: [Fixtures.mic.uid, Fixtures.airPodsIn.uid]), paused: false,
                           unavailable: closedLid)
        #expect(s.reason == .ranked(rank: 1, of: 2))
    }

    @MainActor
    @Test func switcherMovesOffTheDeadMic() throws {
        let system = FakeAudioSystem(devices: devices, defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid))
        let switcher = AutoSwitcher(audio: system) { Priorities(input: [Fixtures.mic.uid]) }
        #expect(switcher.applyNow().isEmpty) // lid open: all good
        switcher.unavailable = { [closedLid] in closedLid }
        let actions = switcher.applyNow()
        #expect(actions == [.init(role: .input, uid: Fixtures.airPodsIn.uid, rank: 1, succeeded: true, cause: .fallback, from: Fixtures.mic.uid)])
        #expect(try system.defaults().input == Fixtures.airPodsIn.uid)
        // Lid opens: back to the MacBook mic.
        switcher.unavailable = { [] }
        switcher.applyNow()
        #expect(try system.defaults().input == Fixtures.mic.uid)
    }
}
