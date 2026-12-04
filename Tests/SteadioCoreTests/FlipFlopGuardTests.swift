import Foundation
import Testing
@testable import SteadioCore

/// A clock the test moves by hand.
@MainActor
private final class TestClock {
    var time = Date(timeIntervalSinceReferenceDate: 0)
    func advance(_ seconds: TimeInterval) { time.addTimeInterval(seconds) }
}

@MainActor
@Suite struct FlipFlopGuardTests {
    /// The USB mic is ranked first; something keeps moving the input to
    /// the AirPods. The switcher isn't started, so every change below is
    /// driven by hand, one correction per `applyNow`.
    private func setUp() -> (AutoSwitcher, FakeAudioSystem, TestClock) {
        let system = FakeAudioSystem(
            devices: [Fixtures.speakers, Fixtures.usbMic, Fixtures.airPodsIn],
            defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.usbMic.uid)
        )
        let clock = TestClock()
        let switcher = AutoSwitcher(audio: system, now: { clock.time }) {
            Priorities(input: [Fixtures.usbMic.uid])
        }
        return (switcher, system, clock)
    }

    /// Something moves the input away; Steadio corrects it.
    @discardableResult
    private func fight(_ switcher: AutoSwitcher, _ system: FakeAudioSystem) -> Bool {
        system.simulateSystemSwitch(.input, to: Fixtures.airPodsIn.uid)
        return !switcher.applyNow().isEmpty
    }

    @Test func correctsUpToTheLimit() throws {
        let (switcher, system, clock) = setUp()
        for _ in 0..<3 {
            #expect(fight(switcher, system))
            clock.advance(5)
        }
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
        #expect(!switcher.isBackedOff(.input))
    }

    @Test func backsOffWhenSomethingKeepsSwitchingBack() throws {
        let (switcher, system, clock) = setUp()
        for _ in 0..<3 { fight(switcher, system); clock.advance(5) }
        #expect(!fight(switcher, system)) // the fourth time in a minute: stop
        #expect(switcher.isBackedOff(.input))
        #expect(try system.defaults().input == Fixtures.airPodsIn.uid)
        // And stays stopped while backed off.
        clock.advance(60)
        #expect(!fight(switcher, system))
    }

    @Test func spacedOutCorrectionsAreFine() {
        let (switcher, system, clock) = setUp()
        for _ in 0..<10 {
            #expect(fight(switcher, system))
            clock.advance(25) // three in any 60 s, never four
        }
        #expect(!switcher.isBackedOff(.input))
    }

    @Test func backOffEndsByItself() throws {
        let (switcher, system, clock) = setUp()
        for _ in 0..<4 { fight(switcher, system); clock.advance(1) }
        #expect(switcher.isBackedOff(.input))
        clock.advance(5 * 60)
        #expect(!switcher.isBackedOff(.input))
        #expect(fight(switcher, system))
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func retryStartsAgainAtOnce() throws {
        let (switcher, system, clock) = setUp()
        for _ in 0..<4 { fight(switcher, system); clock.advance(1) }
        #expect(switcher.isBackedOff(.input))
        switcher.retry(.input)
        #expect(!switcher.isBackedOff(.input))
        #expect(try system.defaults().input == Fixtures.usbMic.uid)
    }

    @Test func otherRolesKeepWorking() throws {
        let (switcher, system, clock) = setUp()
        for _ in 0..<4 { fight(switcher, system); clock.advance(1) }
        #expect(switcher.isBackedOff(.input))
        #expect(!switcher.isBackedOff(.output))
    }
}
