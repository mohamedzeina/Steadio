import Foundation
import Testing
@testable import SteadioCore

/// M5: "when Zoom is running, use the headset".
@Suite struct RulesTests {
    private let devices = [Fixtures.speakers, Fixtures.mic, Fixtures.airPodsOut, Fixtures.airPodsIn, Fixtures.monitorLeft]
    private let zoom = Rule.Condition.appRunning(bundleID: "us.zoom.xos", name: "zoom.us")
    private let ranking = Priorities(output: [Fixtures.speakers.uid], input: [Fixtures.mic.uid])
    private var zoomRunning: RuleContext { RuleContext(runningApps: ["us.zoom.xos"]) }

    private func headsetRule(enabled: Bool = true) -> Rule {
        Rule(isEnabled: enabled, condition: zoom, output: Fixtures.airPodsOut.uid, input: Fixtures.airPodsIn.uid)
    }

    @Test func ruleBeatsTheRankingWhileItHolds() {
        let rule = headsetRule()
        let plan = PolicyEngine.plan(devices: devices, priorities: ranking, rules: [rule], context: zoomRunning)
        #expect(plan.output == .rule(uid: Fixtures.airPodsOut.uid, ruleID: rule.id))
        #expect(plan.input == .rule(uid: Fixtures.airPodsIn.uid, ruleID: rule.id))
        #expect(plan.systemOutput == .noPriorities) // alerts aren't part of rules
    }

    @Test func rankingReturnsWhenTheAppQuits() {
        let plan = PolicyEngine.plan(devices: devices, priorities: ranking, rules: [headsetRule()], context: RuleContext())
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
    }

    @Test func disabledRulesDoNothing() {
        let plan = PolicyEngine.plan(devices: devices, priorities: ranking, rules: [headsetRule(enabled: false)], context: zoomRunning)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
    }

    @Test func disconnectedDeviceFallsThroughToTheRanking() {
        let plan = PolicyEngine.plan(devices: [Fixtures.speakers, Fixtures.mic], priorities: ranking,
                                     rules: [headsetRule()], context: zoomRunning)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
    }

    @Test func roleLeftOutFollowsTheRanking() {
        let rule = Rule(condition: zoom, input: Fixtures.airPodsIn.uid)
        let plan = PolicyEngine.plan(devices: devices, priorities: ranking, rules: [rule], context: zoomRunning)
        #expect(plan.output == .use(uid: Fixtures.speakers.uid, rank: 0))
        #expect(plan.input == .rule(uid: Fixtures.airPodsIn.uid, ruleID: rule.id))
    }

    @Test func firstMatchingRuleWins() {
        let desk = Rule(condition: .displayConnected(id: "lg", name: "LG"), output: Fixtures.monitorLeft.uid)
        let call = headsetRule()
        let both = RuleContext(runningApps: ["us.zoom.xos"], displays: ["lg"])
        #expect(PolicyEngine.plan(devices: devices, priorities: ranking, rules: [desk, call], context: both).output
                == .rule(uid: Fixtures.monitorLeft.uid, ruleID: desk.id))
        #expect(PolicyEngine.plan(devices: devices, priorities: ranking, rules: [call, desk], context: both).output
                == .rule(uid: Fixtures.airPodsOut.uid, ruleID: call.id))
    }

    @Test func ruleOverridesTheIgnoreList() {
        let rule = Rule(condition: zoom, output: Fixtures.monitorLeft.uid)
        let plan = PolicyEngine.plan(devices: devices, priorities: ranking, ignored: Priorities(output: [Fixtures.monitorLeft.uid]),
                                     rules: [rule], context: zoomRunning)
        #expect(plan.output.uid == Fixtures.monitorLeft.uid)
    }

    @Test func ruleCantUseADeadMic() {
        let rule = Rule(condition: zoom, input: Fixtures.mic.uid)
        let plan = PolicyEngine.plan(devices: devices, priorities: Priorities(input: [Fixtures.airPodsIn.uid]),
                                     unavailable: [Fixtures.mic.uid], rules: [rule], context: zoomRunning)
        #expect(plan.input == .use(uid: Fixtures.airPodsIn.uid, rank: 0))
    }

    @Test func statusNamesTheRule() {
        let s = RoleStatus(.output, devices: devices, defaults: DefaultDevices(output: Fixtures.airPodsOut.uid),
                           priorities: ranking, paused: false, rules: [headsetRule()], context: zoomRunning)
        #expect(s.reason == .rule(summary: "zoom.us is running"))
        #expect(s.detail == "Rule · zoom.us is running")
        let waiting = RoleStatus(.output, devices: devices, defaults: DefaultDevices(output: Fixtures.speakers.uid),
                                 priorities: ranking, paused: false, rules: [headsetRule()], context: zoomRunning)
        #expect(waiting.reason == .ruleWants(preferred: "AirPods Pro", summary: "zoom.us is running"))
    }

    @Test func conditionSummaries() {
        #expect(zoom.summary == "zoom.us is running")
        #expect(Rule.Condition.displayConnected(id: "x", name: "LG UltraFine").summary == "LG UltraFine is connected")
    }

    @Test func rulesSurviveSaving() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "steadio-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = SettingsStore(url: url)
        let settings = Settings(rules: [headsetRule(), Rule(isEnabled: false, condition: .displayConnected(id: "lg", name: "LG"))])
        try store.save(settings)
        #expect(try store.load().rules == settings.rules)
    }

    @Test func relevantContextKeepsOnlyWhatRulesName() {
        let context = RuleContext(runningApps: ["us.zoom.xos", "com.apple.Safari", "com.spotify.client"],
                                  displays: ["lg", "dell"])
        let rules = [headsetRule(), Rule(condition: .displayConnected(id: "lg", name: "LG"))]
        #expect(context.relevant(to: rules) == RuleContext(runningApps: ["us.zoom.xos"], displays: ["lg"]))
        #expect(context.relevant(to: []) == RuleContext())
    }

    @Test func relevantContextIgnoresAppsNoRuleNames() {
        let rules = [headsetRule()]
        let before = RuleContext(runningApps: ["us.zoom.xos"]).relevant(to: rules)
        let safariLaunched = RuleContext(runningApps: ["us.zoom.xos", "com.apple.Safari"]).relevant(to: rules)
        #expect(before == safariLaunched)
        let zoomQuit = RuleContext(runningApps: ["com.apple.Safari"]).relevant(to: rules)
        #expect(zoomQuit != before)
    }

    @Test(arguments: [DefaultRole.output, .input])
    func rulesMatchTheSameOnTheRelevantContext(role: DefaultRole) {
        let rules = [headsetRule(), Rule(condition: .displayConnected(id: "lg", name: "LG"), output: Fixtures.speakers.uid)]
        let usable = Set(devices.map(\.uid))
        for context in [RuleContext(), zoomRunning, RuleContext(runningApps: ["x"], displays: ["lg", "dell"])] {
            #expect(rules.match(role, context: context, usable: usable)?.uid
                == rules.match(role, context: context.relevant(to: rules), usable: usable)?.uid)
        }
    }

    @MainActor
    @Test func switcherFollowsTheAppComingAndGoing() throws {
        let system = FakeAudioSystem(devices: devices,
                                     defaults: DefaultDevices(output: Fixtures.speakers.uid, input: Fixtures.mic.uid))
        let switcher = AutoSwitcher(audio: system) { [ranking] in ranking }
        var context = RuleContext()
        switcher.rules = { [headsetRule()] }
        switcher.context = { context }
        #expect(switcher.applyNow().isEmpty)

        context = zoomRunning
        switcher.contextChanged()
        #expect(try system.defaults().output == Fixtures.airPodsOut.uid)
        #expect(try system.defaults().input == Fixtures.airPodsIn.uid)

        context = RuleContext()
        switcher.contextChanged()
        #expect(try system.defaults().output == Fixtures.speakers.uid)
        #expect(try system.defaults().input == Fixtures.mic.uid)
    }
}

@Suite struct RuleEnabledTests {
    private let zoom = Rule(condition: .appRunning(bundleID: "us.zoom.xos", name: "zoom.us"))
    private let tv = Rule(condition: .displayConnected(id: "tv", name: "TV"))

    @Test func turnsOneRuleOffAndOn() {
        var settings = Settings(rules: [zoom, tv])
        settings[ruleEnabled: tv.id] = false
        #expect(settings.rules.map(\.isEnabled) == [true, false])
        #expect(settings[ruleEnabled: tv.id] == false)
        settings[ruleEnabled: tv.id].toggle()
        #expect(settings.rules.map(\.isEnabled) == [true, true])
    }

    @Test func aMissingRuleReadsOffAndIgnoresWrites() {
        var settings = Settings(rules: [zoom])
        #expect(settings[ruleEnabled: tv.id] == false)
        settings[ruleEnabled: tv.id] = true
        #expect(settings.rules == [zoom])
    }
}
