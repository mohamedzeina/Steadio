import Testing
@testable import SteadioCore

@Suite struct SwitchNoticeTests {
    private let names = ["air:out": "AirPods Pro", "air:in": "AirPods Pro", "mac:mic": "MacBook Pro Microphone",
                         "mac:spk": "MacBook Pro Speakers"]
    private func notice(_ actions: [AutoSwitcher.Action]) -> SwitchNotice? {
        SwitchNotice(actions, name: { names[$0] ?? $0 })
    }

    @Test func micKeptAfterAirPodsConnect() {
        let n = notice([.init(role: .input, uid: "mac:mic", rank: 0, succeeded: true, from: "air:in")])
        #expect(n?.title == "Using MacBook Pro Microphone for input")
        #expect(n?.body == "macOS switched to AirPods Pro. MacBook Pro Microphone is first in your ranking.")
    }

    @Test func lowerRankSaysWhy() {
        let n = notice([.init(role: .output, uid: "mac:spk", rank: 1, succeeded: true)])
        #expect(n?.body == "MacBook Pro Speakers is the highest you ranked that's connected.")
    }

    @Test func ruleForBothHalvesOfAHeadset() {
        let cause = AutoSwitcher.Cause.rule(summary: "zoom.us is running")
        let n = notice([.init(role: .output, uid: "air:out", rank: -1, succeeded: true, cause: cause),
                        .init(role: .input, uid: "air:in", rank: -1, succeeded: true, cause: cause)])
        #expect(n?.title == "Using AirPods Pro for output and input")
        #expect(n?.body == "zoom.us is running, so your rule applies.")
    }

    @Test func differentDevicesAreListed() {
        let n = notice([.init(role: .output, uid: "air:out", rank: 0, succeeded: true),
                        .init(role: .input, uid: "mac:mic", rank: 0, succeeded: true)])
        #expect(n?.title == "Output: AirPods Pro · Input: MacBook Pro Microphone")
    }

    @Test func standIn() {
        let n = notice([.init(role: .input, uid: "air:in", rank: 1, succeeded: true, cause: .fallback, from: "mac:mic")])
        #expect(n?.body == "MacBook Pro Microphone can't be used right now.")
    }

    @Test func nothingToSay() {
        #expect(notice([.init(role: .input, uid: "mac:mic", rank: 0, succeeded: false)]) == nil)
        #expect(notice([.init(role: .systemOutput, uid: "mac:spk", rank: 0, succeeded: true)]) == nil)
    }
}
