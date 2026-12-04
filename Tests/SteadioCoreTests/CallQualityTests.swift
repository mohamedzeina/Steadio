import Testing
@testable import SteadioCore

@Suite struct CallQualityTests {
    private let out = AudioDevice(uid: "50-F3-51-B9-BA-C9:output", name: "AirPods Pro", transport: .bluetooth, inputChannels: 0, outputChannels: 2)
    private let mic = AudioDevice(uid: "50-F3-51-B9-BA-C9:input", name: "AirPods Pro", transport: .bluetooth, inputChannels: 1, outputChannels: 0)
    private let otherMic = AudioDevice(uid: "11-22-33-44-55-66:input", name: "AirPods Pro", transport: .bluetooth, inputChannels: 1, outputChannels: 0)

    @Test func sameHeadsetLowersPlayback() {
        #expect(CallQuality.headsetMicLowersPlayback(input: mic, output: out))
    }

    @Test func anotherHeadsetsMicDoesNot() {
        #expect(!CallQuality.headsetMicLowersPlayback(input: otherMic, output: out))
    }

    @Test func macMicKeepsFullQuality() {
        #expect(!CallQuality.headsetMicLowersPlayback(input: Fixtures.mic, output: out))
        #expect(!CallQuality.headsetMicLowersPlayback(input: mic, output: Fixtures.speakers))
        #expect(!CallQuality.headsetMicLowersPlayback(input: nil, output: out))
    }

    @Test func fallsBackToTheNameWithoutAnAddress() {
        #expect(CallQuality.headsetMicLowersPlayback(input: Fixtures.airPodsIn, output: Fixtures.airPodsOut))
    }
}
