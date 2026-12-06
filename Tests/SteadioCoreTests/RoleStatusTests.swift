import Foundation
import Testing
@testable import SteadioCore

@Suite struct RoleStatusTests {
    private let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut, Fixtures.airPodsIn]

    private func status(
        _ role: DefaultRole,
        current: String?,
        _ priorities: Priorities,
        paused: Bool = false
    ) -> RoleStatus {
        var defaults = DefaultDevices()
        defaults[role] = current
        return RoleStatus(role, devices: devices, defaults: defaults, priorities: priorities, paused: paused)
    }

    @Test func rankedDeviceInUse() {
        let s = status(.output, current: Fixtures.airPodsOut.uid, Priorities(output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid]))
        #expect(s.deviceName == "AirPods Pro")
        #expect(s.reason == .ranked(rank: 0, of: 2))
        #expect(s.detail == "Top of your ranking")
    }

    @Test func onlyRankedDevice() {
        let s = status(.input, current: Fixtures.mic.uid, Priorities(input: [Fixtures.mic.uid]))
        #expect(s.detail == "Your only ranked device")
    }

    @Test func nothingRanked() {
        let s = status(.output, current: Fixtures.speakers.uid, Priorities())
        #expect(s.reason == .macOSChoice)
    }

    @Test func rankedDevicesAllOffline() {
        let s = status(.input, current: Fixtures.mic.uid, Priorities(input: [Fixtures.usbMic.uid]))
        #expect(s.reason == .noRankedDeviceConnected)
    }

    @Test func manualPickDiffersFromRanking() {
        // macOS (or the user) moved the mic to the AirPods.
        let s = status(.input, current: Fixtures.airPodsIn.uid, Priorities(input: [Fixtures.mic.uid]))
        #expect(s.reason == .differsFromRanking(preferred: "MacBook Pro Microphone"))
    }

    @Test func pausedWins() {
        let s = status(.output, current: Fixtures.speakers.uid, Priorities(output: [Fixtures.speakers.uid]), paused: true)
        #expect(s.reason == .paused)
    }

    @Test func offBeatsPaused() {
        let s = RoleStatus(.output, devices: devices, defaults: DefaultDevices(output: Fixtures.speakers.uid),
                           priorities: Priorities(output: [Fixtures.speakers.uid]), paused: true, enabled: false)
        #expect(s.reason == .off)
    }

    @Test func manualPickIsShownAsSuch() {
        let s = RoleStatus(.input, devices: devices, defaults: DefaultDevices(input: Fixtures.airPodsIn.uid),
                           priorities: Priorities(input: [Fixtures.mic.uid]), paused: false,
                           manualPick: Fixtures.airPodsIn.uid)
        #expect(s.reason == .manualPick)
    }

    @Test func backedOffSaysWhenItRetries() {
        let until = Date(timeIntervalSinceReferenceDate: 3600)
        let s = RoleStatus(.input, devices: devices, defaults: DefaultDevices(input: Fixtures.airPodsIn.uid),
                           priorities: Priorities(input: [Fixtures.mic.uid]), paused: false, backedOffUntil: until)
        #expect(s.reason == .backedOff(until: until))
        #expect(s.detail.hasPrefix("Something keeps switching this"))
    }

    @Test func noDeviceInUse() {
        #expect(status(.input, current: nil, Priorities()).deviceName == nil)
    }
}
