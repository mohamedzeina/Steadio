import Testing
@testable import SteadioCore

@Suite struct DeviceSymbolTests {
    private func output(_ name: String, _ transport: Transport) -> AudioDevice {
        AudioDevice(uid: name, name: name, transport: transport, inputChannels: 0, outputChannels: 2)
    }

    @Test(arguments: [
        ("Mohamed Zeina - AirPods Pro", Transport.bluetooth, "airpodspro"),
        ("AirPods Max", .bluetooth, "airpodsmax"),
        ("Sam's AirPods", .bluetooth, "airpods.gen4"),
        ("Beats Studio Pro", .bluetooth, "beats.headphones"),
        ("WH-1000XM5 Headphones", .bluetooth, "headphones"),
        ("JBL Flip", .bluetooth, "headphones"),
        ("MacBook Pro Speakers", .builtIn, "laptopcomputer"),
        ("External Headphones", .builtIn, "headphones"),
        ("LG HDR 4K", .hdmi, "display"),
        ("DELL U2723QE", .displayPort, "display"),
        ("Living Room", .airPlay, "airplayaudio"),
        ("Scarlett 2i2", .usb, "hifispeaker"),
        ("BlackHole 2ch", .virtual, "waveform"),
    ])
    func picksASymbol(name: String, transport: Transport, expected: String) {
        #expect(symbolNames(forOutput: output(name, transport)).first == expected)
    }

    @Test func noOutputShowsMuted() {
        #expect(symbolNames(forOutput: nil) == ["speaker.slash"])
    }

    @Test func thunderboltDisplayVersusInterface() {
        #expect(symbolNames(forOutput: output("Studio Display", .thunderbolt)).first == "display")
        #expect(symbolNames(forOutput: output("Apollo Twin", .thunderbolt)).first == "hifispeaker")
    }

    @Test func everyListEndsWithASymbolOnAllSupportedMacOS() {
        // speaker.wave.2, headphones and the rest exist since macOS 11.
        let safe: Set = ["speaker.wave.2", "headphones", "speaker.slash"]
        let devices: [AudioDevice?] = [nil] + Transport.allCases.map { output("Device", $0) }
            + ["AirPods", "AirPods Pro", "AirPods Max", "Beats"].map { output($0, .bluetooth) }
        for device in devices {
            #expect(safe.contains(symbolNames(forOutput: device).last ?? ""), "\(String(describing: device))")
        }
    }

    @Test(arguments: [
        ("MacBook Pro Microphone", Transport.builtIn, "laptopcomputer"),
        ("Mohamed Zeina - AirPods Pro", .bluetooth, "airpodspro"),
        ("Mohamed's iPhone Microphone", .continuityCamera, "iphone"),
        ("Yeti", .usb, "mic.fill"),
        ("Studio Display Microphone", .thunderbolt, "display"),
        ("Jabra Evolve", .bluetooth, "headphones"),
        ("ZoomAudioDevice", .virtual, "waveform"),
    ])
    func picksAnInputSymbol(name: String, transport: Transport, expected: String) {
        let device = AudioDevice(uid: name, name: name, transport: transport, inputChannels: 1, outputChannels: 0)
        #expect(symbolNames(forInput: device).first == expected)
    }

    @Test func noInputShowsMutedMic() {
        #expect(symbolNames(forInput: nil) == ["mic.slash"])
    }
}
