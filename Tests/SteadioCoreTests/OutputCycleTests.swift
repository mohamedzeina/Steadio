import Testing
@testable import SteadioCore

@Suite struct OutputCycleTests {
    private let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut, Fixtures.airPodsIn, Fixtures.monitorLeft]

    @Test func rankedFirstThenTheRest() {
        let ranking = Priorities(output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid])
        #expect(OutputCycle.next(after: Fixtures.airPodsOut.uid, devices: devices, priorities: ranking)?.uid == Fixtures.speakers.uid)
        #expect(OutputCycle.next(after: Fixtures.speakers.uid, devices: devices, priorities: ranking)?.uid == Fixtures.monitorLeft.uid)
    }

    @Test func wrapsRound() {
        let ranking = Priorities(output: [Fixtures.airPodsOut.uid])
        #expect(OutputCycle.next(after: Fixtures.monitorLeft.uid, devices: devices, priorities: ranking)?.uid == Fixtures.airPodsOut.uid)
    }

    @Test func skipsInputsAndIgnoredDevices() {
        let next = OutputCycle.next(after: Fixtures.speakers.uid, devices: devices, priorities: Priorities(),
                                    ignored: Priorities(output: [Fixtures.airPodsOut.uid]))
        #expect(next?.uid == Fixtures.monitorLeft.uid)
    }

    @Test func unknownCurrentStartsAtTheTop() {
        #expect(OutputCycle.next(after: nil, devices: devices, priorities: Priorities(output: [Fixtures.airPodsOut.uid]))?.uid
                == Fixtures.airPodsOut.uid)
    }

    @Test func nowhereElseToGo() {
        #expect(OutputCycle.next(after: Fixtures.speakers.uid, devices: [Fixtures.speakers, Fixtures.mic], priorities: Priorities()) == nil)
    }
}
