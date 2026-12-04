import Foundation
import Testing
@testable import SteadioCore

@Suite struct PriorityEditingTests {
    @Test func moveToTopAddsOrPromotes() {
        var priorities = Priorities(output: ["a", "b", "c"])
        priorities.moveToTop("c", for: .output)
        #expect(priorities.output == ["c", "a", "b"])
        priorities.moveToTop("new", for: .output)
        #expect(priorities.output == ["new", "c", "a", "b"])
    }

    @Test func appendSkipsDuplicates() {
        var priorities = Priorities(input: ["a"])
        priorities.append("a", for: .input)
        priorities.append("b", for: .input)
        #expect(priorities.input == ["a", "b"])
    }

    @Test func removeOnlyTouchesThatRole() {
        var priorities = Priorities(output: ["a", "b"], systemOutput: ["a"])
        priorities.remove("a", from: .output)
        #expect(priorities.output == ["b"])
        #expect(priorities.systemOutput == ["a"])
    }

    @Test(arguments: [
        // (dragged rows, dropped before, result), matching SwiftUI's onMove.
        ([0], 3, ["b", "c", "a", "d"]),
        ([3], 0, ["d", "a", "b", "c"]),
        ([1], 2, ["a", "b", "c", "d"]), // dropped where it already was
        ([0, 2], 4, ["b", "d", "a", "c"]),
        ([1, 3], 0, ["b", "d", "a", "c"]),
    ])
    func moveMatchesSwiftUI(source: [Int], destination: Int, expected: [String]) {
        var priorities = Priorities(output: ["a", "b", "c", "d"])
        priorities.move(.output, fromOffsets: IndexSet(source), toOffset: destination)
        #expect(priorities.output == expected)
    }
}

@Suite struct SettingsTests {
    @Test func rankedRowsShowOfflineDevicesByLastKnownName() {
        var settings = Settings(priorities: Priorities(output: [Fixtures.airPodsOut.uid, Fixtures.speakers.uid]))
        settings.noteNames(of: [Fixtures.airPodsOut, Fixtures.speakers])

        let rows = settings.ranked(.output, connected: [Fixtures.speakers])
        #expect(rows == [
            RankedDevice(uid: Fixtures.airPodsOut.uid, name: "AirPods Pro", isConnected: false),
            RankedDevice(uid: Fixtures.speakers.uid, name: "MacBook Pro Speakers", isConnected: true),
        ])
    }

    @Test func olderSettingsFilesStillLoad() throws {
        // Written before menuBarIcon existed.
        let old = #"{"deviceNames":{"a":"Speakers"},"priorities":{"input":[],"output":["a"],"systemOutput":[]}}"#
        let settings = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        #expect(settings.priorities.output == ["a"])
        #expect(settings.menuBarIcon == .steadio)
        #expect(settings.autoSwitch)
    }

    @Test func menuBarIconRoundTrips() throws {
        let settings = Settings(menuBarIcon: .currentOutput)
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }

    @Test func neverSeenDeviceFallsBackToUID() {
        let settings = Settings(priorities: Priorities(input: ["mystery"]))
        #expect(settings.ranked(.input, connected: []).first?.name == "mystery")
    }

    @Test func connectedButWrongDirectionCountsAsOffline() {
        let settings = Settings(priorities: Priorities(output: [Fixtures.mic.uid]))
        #expect(settings.ranked(.output, connected: [Fixtures.mic]).first?.isConnected == false)
    }
}

@Suite struct SettingsStoreTests {
    private func temporaryStore() -> SettingsStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: "steadio-tests-\(UUID().uuidString)")
        return SettingsStore(url: folder.appending(path: "nested/settings.json"))
    }

    @Test func loadWithoutAFileGivesDefaults() throws {
        #expect(try temporaryStore().load() == Settings())
    }

    @Test func saveThenLoadRoundTrips() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent().deletingLastPathComponent()) }
        let settings = Settings(
            priorities: Priorities(output: ["a", "b"], input: ["c"]),
            deviceNames: ["a": "Speakers", "c": "Yeti"]
        )
        try store.save(settings)
        #expect(try store.load() == settings)
    }

    @Test func corruptFileThrowsInsteadOfSilentlyResetting() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent().deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        #expect(throws: (any Error).self) { try store.load() }
    }
}
