import Foundation
import Testing
@testable import SteadioCore

@Suite struct OnboardingTests {
    private let iPhone = AudioDevice(uid: "phone", name: "iPhone Microphone", transport: .continuityCamera, inputChannels: 1, outputChannels: 0)

    @Test func suggestsTheMacsMicOverHeadsets() {
        #expect(Onboarding.suggestedMic(in: [iPhone, Fixtures.airPodsIn, Fixtures.mic])?.uid == Fixtures.mic.uid)
        #expect(Onboarding.suggestedMic(in: [iPhone, Fixtures.airPodsIn, Fixtures.usbMic])?.uid == Fixtures.usbMic.uid)
        #expect(Onboarding.suggestedMic(in: [iPhone, Fixtures.airPodsIn]) == nil)
    }

    @Test func suggestsHeadphonesWhenThere() {
        #expect(Onboarding.suggestedOutput(in: Fixtures.all)?.uid == Fixtures.airPodsOut.uid)
        // Without headphones, nothing: ranking only the speakers would pull
        // sound off AirPods that connect later.
        #expect(Onboarding.suggestedOutput(in: [Fixtures.monitorLeft, Fixtures.speakers]) == nil)
    }

    @Test func headphonesFirstThenSpeakers() {
        let settings = Onboarding.apply(mic: Fixtures.mic, output: Fixtures.airPodsOut, devices: Fixtures.all, to: Settings(setUpDone: false))
        #expect(settings.priorities.output == [Fixtures.airPodsOut.uid, Fixtures.speakers.uid])
        #expect(settings.priorities.input == [Fixtures.mic.uid])
        #expect(settings.setUpDone)
        #expect(settings.deviceNames[Fixtures.airPodsOut.uid] == "AirPods Pro")
    }

    @Test func speakersAloneWhenChosen() {
        let settings = Onboarding.apply(mic: nil, output: Fixtures.speakers, devices: Fixtures.all, to: Settings())
        #expect(settings.priorities.output == [Fixtures.speakers.uid])
        #expect(settings.priorities.input.isEmpty)
    }

    @Test func keepsWhatWasAlreadyRanked() {
        let before = Settings(priorities: Priorities(input: [Fixtures.usbMic.uid]))
        let settings = Onboarding.apply(mic: Fixtures.mic, output: nil, devices: Fixtures.all, to: before)
        #expect(settings.priorities.input == [Fixtures.mic.uid, Fixtures.usbMic.uid])
    }

    @Test func existingUsersSkipTheWelcome() throws {
        let old = #"{"priorities":{"output":[],"input":[],"systemOutput":[]},"deviceNames":{}}"#
        #expect(try JSONDecoder().decode(Settings.self, from: Data(old.utf8)).setUpDone)
        #expect(!Settings().setUpDone)
    }
}
