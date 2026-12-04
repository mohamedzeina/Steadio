import Foundation
import Testing
@testable import SteadioCore


@Suite struct PolicyEngineTests {
    @Test func emptyPrioritiesHaveNoOpinion() {
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.mic], priorities: Priorities())
        #expect(plan.output == .noPriorities)
        #expect(plan.input == .noPriorities)
        #expect(plan.systemOutput == .noPriorities)
        #expect(plan.changes(from: DefaultDevices()).isEmpty)
    }

    @Test func noDevicesConnected() {
        let plan = PolicyEngine.plan(devices: [], priorities: Priorities(output: [Fixtures.speakers.uid]))
        #expect(plan.output == .noRankedDeviceConnected)
    }

    @Test func picksHighestRankedConnectedDevice() {
        let priorities = Priorities(output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.airPodsOut], priorities: priorities)
        #expect(plan.output == .use(uid: Fixtures.airPodsOut.uid, rank: 0))
    }

    @Test func fallsBackWhenTopDeviceIsOffline() {
        let priorities = Priorities(output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers], priorities: priorities)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 1))
    }

    @Test func unknownDevicesAreNeverChosen() {
        let plan = PolicyEngine.plan(devices: [Fixtures.airPodsOut], priorities: Priorities(output: [Fixtures.speakers.uid]))
        #expect(plan.output == .noRankedDeviceConnected)
        #expect(plan.changes(from: DefaultDevices(output: Fixtures.airPodsOut.uid)).isEmpty)
    }

    @Test func duplicateUIDKeepsItsHigherRank() {
        let priorities = Priorities(output: [Fixtures.speakers.uid, Fixtures.airPodsOut.uid, Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.airPodsOut, Fixtures.speakers], priorities: priorities)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
    }

    @Test func deviceMustSupportTheRole() {
        // A mic ranked as an output is skipped, not chosen.
        let priorities = Priorities(output: [Fixtures.usbMic.uid, Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.usbMic, Fixtures.speakers], priorities: priorities)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 1))
    }

    @Test func micPinningWithAirPodsConnected() {
        // AirPods for listening, the USB mic for talking: the two halves of
        // the headset are separate devices, so this needs no special case.
        let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut, Fixtures.airPodsIn, Fixtures.usbMic]
        let priorities = Priorities(
            output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid],
            input: [Fixtures.usbMic.uid, Fixtures.mic.uid]
        )
        let plan = PolicyEngine.plan(devices: devices, priorities: priorities)
        let macOSChose = DefaultDevices(output: Fixtures.airPodsOut.uid, input: Fixtures.airPodsIn.uid, systemOutput: Fixtures.speakers.uid)
        let changes = plan.changes(from: macOSChose)
        #expect(changes.count == 1)
        #expect(changes.first?.role == .input)
        #expect(changes.first?.uid == Fixtures.usbMic.uid)
    }

    @Test func changesAreEmptyWhenAlreadyCorrect() {
        let priorities = Priorities(output: [Fixtures.speakers.uid], input: [Fixtures.mic.uid], systemOutput: [Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.mic], priorities: priorities)
        let current = DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid, systemOutput: Fixtures.speakers.uid)
        #expect(plan.changes(from: current).isEmpty)
    }

    @Test func changesComeInRoleOrder() {
        let priorities = Priorities(output: [Fixtures.speakers.uid], input: [Fixtures.mic.uid], systemOutput: [Fixtures.speakers.uid])
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.mic], priorities: priorities)
        #expect(plan.changes(from: DefaultDevices()).map(\.role) == [.output, .input, .systemOutput])
    }

    @Test func prioritiesRoundTripThroughJSON() throws {
        let priorities = Priorities(output: ["a", "b"], input: ["c"])
        let data = try JSONEncoder().encode(priorities)
        #expect(try JSONDecoder().decode(Priorities.self, from: data) == priorities)
    }
}
