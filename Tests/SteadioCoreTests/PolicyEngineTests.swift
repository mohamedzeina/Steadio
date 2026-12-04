import Foundation
import Testing
@testable import SteadioCore

private let builtInSpeakers = AudioDevice(uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", transport: .builtIn, inputChannels: 0, outputChannels: 2)
private let builtInMic = AudioDevice(uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone", transport: .builtIn, inputChannels: 1, outputChannels: 0)
private let airPodsOut = AudioDevice(uid: "AA-BB:output", name: "AirPods Pro", transport: .bluetooth, inputChannels: 0, outputChannels: 2)
private let airPodsIn = AudioDevice(uid: "AA-BB:input", name: "AirPods Pro", transport: .bluetooth, inputChannels: 1, outputChannels: 0)
private let usbMic = AudioDevice(uid: "usb-mic", name: "Yeti", transport: .usb, inputChannels: 2, outputChannels: 0)

@Suite struct PolicyEngineTests {
    @Test func emptyPrioritiesHaveNoOpinion() {
        let plan = PolicyEngine.plan(devices: [builtInSpeakers, builtInMic], priorities: Priorities())
        #expect(plan.output == .noPriorities)
        #expect(plan.input == .noPriorities)
        #expect(plan.systemOutput == .noPriorities)
        #expect(plan.changes(from: DefaultDevices()).isEmpty)
    }

    @Test func noDevicesConnected() {
        let plan = PolicyEngine.plan(devices: [], priorities: Priorities(output: [builtInSpeakers.uid]))
        #expect(plan.output == .noRankedDeviceConnected)
    }

    @Test func picksHighestRankedConnectedDevice() {
        let priorities = Priorities(output: [airPodsOut.uid, builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [builtInSpeakers, airPodsOut], priorities: priorities)
        #expect(plan.output == .use(uid: airPodsOut.uid, rank: 0))
    }

    @Test func fallsBackWhenTopDeviceIsOffline() {
        let priorities = Priorities(output: [airPodsOut.uid, builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [builtInSpeakers], priorities: priorities)
        #expect(plan.output == .use(uid: builtInSpeakers.uid, rank: 1))
    }

    @Test func unknownDevicesAreNeverChosen() {
        let plan = PolicyEngine.plan(devices: [airPodsOut], priorities: Priorities(output: [builtInSpeakers.uid]))
        #expect(plan.output == .noRankedDeviceConnected)
        #expect(plan.changes(from: DefaultDevices(output: airPodsOut.uid)).isEmpty)
    }

    @Test func duplicateUIDKeepsItsHigherRank() {
        let priorities = Priorities(output: [builtInSpeakers.uid, airPodsOut.uid, builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [airPodsOut, builtInSpeakers], priorities: priorities)
        #expect(plan.output == .use(uid: builtInSpeakers.uid, rank: 0))
    }

    @Test func deviceMustSupportTheRole() {
        // A mic ranked as an output is skipped, not chosen.
        let priorities = Priorities(output: [usbMic.uid, builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [usbMic, builtInSpeakers], priorities: priorities)
        #expect(plan.output == .use(uid: builtInSpeakers.uid, rank: 1))
    }

    @Test func micPinningWithAirPodsConnected() {
        // AirPods for listening, the USB mic for talking: the two halves of
        // the headset are separate devices, so this needs no special case.
        let devices = [builtInSpeakers, builtInMic, airPodsOut, airPodsIn, usbMic]
        let priorities = Priorities(
            output: [airPodsOut.uid, builtInSpeakers.uid],
            input: [usbMic.uid, builtInMic.uid]
        )
        let plan = PolicyEngine.plan(devices: devices, priorities: priorities)
        let macOSChose = DefaultDevices(output: airPodsOut.uid, input: airPodsIn.uid, systemOutput: builtInSpeakers.uid)
        let changes = plan.changes(from: macOSChose)
        #expect(changes.count == 1)
        #expect(changes.first?.role == .input)
        #expect(changes.first?.uid == usbMic.uid)
    }

    @Test func changesAreEmptyWhenAlreadyCorrect() {
        let priorities = Priorities(output: [builtInSpeakers.uid], input: [builtInMic.uid], systemOutput: [builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [builtInSpeakers, builtInMic], priorities: priorities)
        let current = DefaultDevices(output: builtInSpeakers.uid, input: builtInMic.uid, systemOutput: builtInSpeakers.uid)
        #expect(plan.changes(from: current).isEmpty)
    }

    @Test func changesComeInRoleOrder() {
        let priorities = Priorities(output: [builtInSpeakers.uid], input: [builtInMic.uid], systemOutput: [builtInSpeakers.uid])
        let plan = PolicyEngine.plan(devices: [builtInSpeakers, builtInMic], priorities: priorities)
        #expect(plan.changes(from: DefaultDevices()).map(\.role) == [.output, .input, .systemOutput])
    }

    @Test func prioritiesRoundTripThroughJSON() throws {
        let priorities = Priorities(output: ["a", "b"], input: ["c"])
        let data = try JSONEncoder().encode(priorities)
        #expect(try JSONDecoder().decode(Priorities.self, from: data) == priorities)
    }
}
