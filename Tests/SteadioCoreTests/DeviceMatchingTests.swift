import Testing
@testable import SteadioCore

@Suite struct DeviceMatchingTests {
    private let devices = Fixtures.all

    @Test func matchesByUID() throws {
        #expect(try findDevice("usb-mic", in: devices, for: .input).get() == Fixtures.usbMic)
    }

    @Test func matchesExactNameIgnoringCase() throws {
        #expect(try findDevice("yeti", in: devices, for: .input).get() == Fixtures.usbMic)
    }

    @Test func matchesUniquePartOfName() throws {
        #expect(try findDevice("speak", in: devices, for: .output).get() == Fixtures.speakers)
    }

    @Test func trimsWhitespace() throws {
        #expect(try findDevice("  Yeti ", in: devices, for: .input).get() == Fixtures.usbMic)
    }

    @Test(arguments: [
        (DefaultRole.output, Fixtures.airPodsOut),
        (DefaultRole.systemOutput, Fixtures.airPodsOut),
        (DefaultRole.input, Fixtures.airPodsIn),
    ])
    func headsetHalfFollowsTheRole(role: DefaultRole, expected: AudioDevice) throws {
        // Both halves are called "AirPods Pro"; the role decides which is meant.
        #expect(try findDevice("AirPods Pro", in: devices, for: role).get() == expected)
    }

    @Test func onlyConsidersDevicesThatFitTheRole() {
        #expect(findDevice("Yeti", in: devices, for: .output) == .failure(.noMatch(query: "Yeti", role: .output)))
    }

    @Test func uidOfWrongDirectionDoesNotMatch() {
        #expect(findDevice("usb-mic", in: devices, for: .output) == .failure(.noMatch(query: "usb-mic", role: .output)))
    }

    @Test func noMatch() {
        #expect(findDevice("Sonos", in: devices, for: .output) == .failure(.noMatch(query: "Sonos", role: .output)))
    }

    @Test func ambiguousPartialNameListsCandidates() throws {
        // "MacBook" is in both built-in names, but only one is an input…
        #expect(try findDevice("MacBook", in: devices, for: .input).get() == Fixtures.mic)
        // …so make a real clash among outputs.
        let withMonitor = devices + [Fixtures.monitorLeft]
        #expect(findDevice("o", in: withMonitor, for: .output)
            == .failure(.ambiguous(query: "o", candidates: ["MacBook Pro Speakers", "AirPods Pro", "LG Monitor"])))
    }

    @Test func ambiguousExactNameListsUIDs() throws {
        // Two devices with the same name can only be told apart by UID.
        let twoMonitors = [Fixtures.monitorLeft, Fixtures.monitorRight]
        #expect(findDevice("LG Monitor", in: twoMonitors, for: .output)
            == .failure(.ambiguous(query: "LG Monitor", candidates: ["hdmi-1", "hdmi-2"])))
        #expect(try findDevice("hdmi-2", in: twoMonitors, for: .output).get() == Fixtures.monitorRight)
    }

    @Test func emptyDeviceList() {
        #expect(findDevice("anything", in: [], for: .input) == .failure(.noMatch(query: "anything", role: .input)))
    }
}
