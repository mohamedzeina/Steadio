@testable import SteadioCore

/// Devices shaped like the ones on a real Mac, including a Bluetooth
/// headset split into its `:output` and `:input` halves (as on macOS 26).
enum Fixtures {
    static let speakers = AudioDevice(uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", transport: .builtIn, inputChannels: 0, outputChannels: 2)
    static let mic = AudioDevice(uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone", transport: .builtIn, inputChannels: 1, outputChannels: 0)
    static let airPodsOut = AudioDevice(uid: "AA-BB:output", name: "AirPods Pro", transport: .bluetooth, inputChannels: 0, outputChannels: 2)
    static let airPodsIn = AudioDevice(uid: "AA-BB:input", name: "AirPods Pro", transport: .bluetooth, inputChannels: 1, outputChannels: 0)
    static let usbMic = AudioDevice(uid: "usb-mic", name: "Yeti", transport: .usb, inputChannels: 2, outputChannels: 0)
    static let monitorLeft = AudioDevice(uid: "hdmi-1", name: "LG Monitor", transport: .hdmi, inputChannels: 0, outputChannels: 2)
    static let monitorRight = AudioDevice(uid: "hdmi-2", name: "LG Monitor", transport: .displayPort, inputChannels: 0, outputChannels: 2)

    static let all = [speakers, mic, airPodsOut, airPodsIn, usbMic]
}

/// Wait until `condition` holds, checking every 10 ms, for up to `timeout`.
/// Tests that wait on the switcher's tasks use this instead of a fixed
/// sleep, which can be too short on a busy CI runner.
@MainActor
func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition(), clock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// Wait until the switcher has handled every event the fake system sent
/// it and is no longer settling: what a fixed sleep only guessed at.
@MainActor
func waitForSettle(_ switcher: AutoSwitcher, _ system: FakeAudioSystem) async throws {
    try await waitUntil { switcher.handledEvents >= system.deliveredEvents && !switcher.isSettling }
}
