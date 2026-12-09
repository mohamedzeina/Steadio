import Testing
@testable import SteadioCore

@MainActor
@Suite struct DeviceMenuModelTests {
    private func makeModel() -> (DeviceMenuModel, FakeAudioSystem) {
        let virtualOut = AudioDevice(uid: "zoom", name: "ZoomAudioDevice", transport: .virtual, inputChannels: 2, outputChannels: 2)
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.mic, virtualOut],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid, systemOutput: Fixtures.speakers.uid)
        )
        return (DeviceMenuModel(audio: system), system)
    }

    @Test func startReadsCurrentState() {
        let (model, _) = makeModel()
        model.start()
        defer { model.stop() }
        #expect(model.hardware(for: .output) == [Fixtures.speakers])
        #expect(model.hardware(for: .input) == [Fixtures.mic])
        #expect(model.virtual(for: .output).map(\.uid) == ["zoom"])
        #expect(model.isCurrent(Fixtures.speakers, for: .output))
    }

    @Test func choicesListHardwareThenVirtual() {
        let (model, system) = makeModel()
        system.connect(Fixtures.airPodsOut)
        model.start()
        defer { model.stop() }
        #expect(model.choices(for: .output).map(\.uid) == [Fixtures.speakers.uid, Fixtures.airPodsOut.uid, "zoom"])
        #expect(model.choices(for: .input).map(\.uid) == [Fixtures.mic.uid, "zoom"])
    }

    @Test func deviceByUIDOnlyFindsOnesThatFitTheRole() {
        let (model, _) = makeModel()
        model.start()
        defer { model.stop() }
        #expect(model.device(uid: Fixtures.mic.uid, for: .input) == Fixtures.mic)
        #expect(model.device(uid: Fixtures.mic.uid, for: .output) == nil) // a mic can't play sound
        #expect(model.device(uid: Fixtures.airPodsOut.uid, for: .output) == nil) // not connected
    }

    @Test func selectSwitchesTheDefault() throws {
        let (model, system) = makeModel()
        system.connect(Fixtures.usbMic)
        model.start()
        defer { model.stop() }
        model.select(Fixtures.usbMic, for: .input)
        #expect(model.isCurrent(Fixtures.usbMic, for: .input))
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
        #expect(model.lastError == nil)
    }

    @Test func selectFailureIsShown() {
        let (model, _) = makeModel()
        model.start()
        defer { model.stop() }
        model.select(Fixtures.airPodsOut, for: .output) // not connected
        #expect(model.lastError?.contains("AirPods Pro") == true)
        #expect(model.isCurrent(Fixtures.speakers, for: .output))
    }

    @Test func currentDeviceFollowsTheDefault() {
        let (model, _) = makeModel()
        model.start()
        defer { model.stop() }
        #expect(model.currentDevice(for: .output) == Fixtures.speakers)
        model.apply(.defaultsChanged(DefaultDevices(output: "gone")))
        #expect(model.currentDevice(for: .output) == nil)
    }

    @Test func followsEvents() {
        let (model, _) = makeModel()
        model.apply(.devicesChanged([Fixtures.speakers, Fixtures.airPodsOut]))
        model.apply(.defaultsChanged(DefaultDevices(output: Fixtures.airPodsOut.uid)))
        #expect(model.hardware(for: .output) == [Fixtures.speakers, Fixtures.airPodsOut])
        #expect(model.isCurrent(Fixtures.airPodsOut, for: .output))
    }

    @Test func eventsReachTheModelWhileStarted() async {
        let (model, system) = makeModel()
        model.start()
        defer { model.stop() }
        system.connect(Fixtures.airPodsOut)
        // The listening task delivers on the main actor; give it a turn.
        for _ in 0..<100 where !model.devices.contains(Fixtures.airPodsOut) {
            await Task.yield()
        }
        #expect(model.devices.contains(Fixtures.airPodsOut))
    }
}
