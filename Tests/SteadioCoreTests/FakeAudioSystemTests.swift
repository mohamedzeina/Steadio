import Testing
@testable import SteadioCore

@Suite struct FakeAudioSystemTests {
    private func makeSystem() -> FakeAudioSystem {
        FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid, systemOutput: Fixtures.speakers.uid)
        )
    }

    /// The next `count` events from a stream opened before `action` runs.
    private func events(
        _ count: Int,
        from system: FakeAudioSystem,
        after action: () throws -> Void
    ) async rethrows -> [AudioSystemEvent] {
        let stream = system.events()
        try action()
        var collected: [AudioSystemEvent] = []
        for await event in stream {
            collected.append(event)
            if collected.count == count { break }
        }
        return collected
    }

    @Test func setDefaultChangesTheDefault() throws {
        let system = makeSystem()
        system.connect(Fixtures.usbMic)
        try system.setDefault(.input, to: Fixtures.usbMic.uid)
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
        #expect(system.setDefaultCalls.map(\.uid) == [Fixtures.usbMic.uid])
    }

    @Test func setDefaultRejectsUnknownDevice() {
        let system = makeSystem()
        #expect(throws: AudioSystemError.deviceNotFound("nope")) {
            try system.setDefault(.output, to: "nope")
        }
        // Failed calls are still recorded, so tests can see what was tried.
        #expect(system.setDefaultCalls.count == 1)
    }

    @Test func setDefaultRejectsWrongDirection() throws {
        let system = makeSystem()
        #expect(throws: AudioSystemError.unsupported(device: Fixtures.mic.name, role: .output)) {
            try system.setDefault(.output, to: Fixtures.mic.uid)
        }
        #expect(try system.defaults().output == Fixtures.speakers.uid)
    }

    @Test func connectReplacesADeviceWithTheSameUID() throws {
        let system = makeSystem()
        let renamed = AudioDevice(uid: Fixtures.mic.uid, name: "Renamed", transport: .builtIn, inputChannels: 1, outputChannels: 0)
        system.connect(renamed)
        let devices = try system.devices()
        #expect(devices.count == 2)
        #expect(devices.contains(renamed))
    }

    @Test func disconnectMovesItsDefaultsToAnotherDevice() throws {
        let system = makeSystem()
        system.connect(Fixtures.airPodsOut)
        try system.setDefault(.output, to: Fixtures.airPodsOut.uid)
        system.disconnect(Fixtures.airPodsOut.uid)
        #expect(try system.defaults().output == Fixtures.speakers.uid)
        #expect(try system.defaults().systemOutput == Fixtures.speakers.uid)
    }

    @Test func disconnectingTheLastCapableDeviceClearsTheDefault() throws {
        let system = makeSystem()
        system.disconnect(Fixtures.mic.uid)
        #expect(try system.defaults().input == nil)
    }

    @Test func connectEmitsTheNewList() async {
        let system = makeSystem()
        let events = await events(1, from: system) { system.connect(Fixtures.usbMic) }
        #expect(events == [.devicesChanged([Fixtures.speakers, Fixtures.mic, Fixtures.usbMic])])
    }

    @Test func setDefaultEmitsOnlyWhenSomethingChanges() async throws {
        let system = makeSystem()
        system.connect(Fixtures.usbMic)
        let events = try await events(1, from: system) {
            try system.setDefault(.output, to: Fixtures.speakers.uid) // already the default: silent
            try system.setDefault(.input, to: Fixtures.usbMic.uid)
        }
        #expect(events == [.defaultsChanged(DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid, systemOutput: Fixtures.speakers.uid))])
    }

    @Test func disconnectEmitsDevicesThenDefaults() async {
        let system = makeSystem()
        let events = await events(2, from: system) { system.disconnect(Fixtures.mic.uid) }
        #expect(events == [
            .devicesChanged([Fixtures.speakers]),
            .defaultsChanged(DefaultDevices(output: Fixtures.speakers.uid, input: nil, systemOutput: Fixtures.speakers.uid)),
        ])
    }

    @Test func systemSwitchBypassesSetDefault() async throws {
        // macOS moving the input to AirPods on its own, the core problem.
        let system = makeSystem()
        system.connect(Fixtures.airPodsIn)
        let events = await events(1, from: system) { system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid) }
        #expect(events.first == .defaultsChanged(DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.airPodsIn.uid, systemOutput: Fixtures.speakers.uid)))
        #expect(system.setDefaultCalls.isEmpty)
    }

    @Test func everyStreamGetsEveryEvent() async {
        let system = makeSystem()
        let first = system.events()
        let second = system.events()
        system.connect(Fixtures.usbMic)
        var a = first.makeAsyncIterator()
        var b = second.makeAsyncIterator()
        let fromFirst = await a.next()
        let fromSecond = await b.next()
        #expect(fromFirst == fromSecond)
        #expect(fromFirst != nil)
    }
}
