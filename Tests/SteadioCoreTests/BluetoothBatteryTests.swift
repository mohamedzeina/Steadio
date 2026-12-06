import Foundation
import Testing
@testable import SteadioCore

@Suite struct BluetoothBatteryTests {
    /// Shaped like macOS 27's output, trimmed.
    private let sample = #"""
    {"SPBluetoothDataType":[{
      "controller_properties":{"controller_address":"AA:BB:CC:DD:EE:FF"},
      "device_connected":[
        {"Sam - AirPods Pro":{"device_address":"50:F3:51:B9:BA:C9","device_batteryLevelCase":"%19",
          "device_batteryLevelLeft":"%98","device_batteryLevelRight":"100%","device_minorType":"Headphones"}},
        {"WH-1000XM5":{"device_address":"11:22:33:44:55:66","device_batteryLevelMain":"70 %"}},
        {"Magic Keyboard":{"device_address":"77:88:99:AA:BB:CC"}}
      ],
      "device_not_connected":[{"Old AirPods":{"device_address":"DE:AD:BE:EF:00:01","device_batteryLevelLeft":"5%"}}]
    }]}
    """#

    @Test func parsesAirPodsAndSingleLevels() {
        let levels = BluetoothBattery.parse(Data(sample.utf8))
        #expect(levels["50F351B9BAC9"] == BatteryLevels(left: 98, right: 100, chargingCase: 19))
        #expect(levels["112233445566"] == BatteryLevels(main: 70))
    }

    @Test func skipsDevicesWithoutLevelsAndDisconnectedOnes() {
        let levels = BluetoothBattery.parse(Data(sample.utf8))
        #expect(levels["778899AABBCC"] == nil)
        #expect(levels["DEADBEEF0001"] == nil)
        #expect(levels.count == 2)
    }

    @Test func badInputGivesNothing() {
        #expect(BluetoothBattery.parse(Data("not json".utf8)).isEmpty)
        #expect(BluetoothBattery.parse(Data(#"{"other":1}"#.utf8)).isEmpty)
    }

    @Test(arguments: [("%19", 19), ("19%", 19), ("19 %", 19), ("100%", 100)])
    func readsPercentInAnyFormat(text: String, expected: Int) {
        #expect(BluetoothBattery.percent(text) == expected)
    }

    @Test func rejectsNonsensePercent() {
        #expect(BluetoothBattery.percent("250%") == nil)
        #expect(BluetoothBattery.percent("n/a") == nil)
        #expect(BluetoothBattery.percent(nil) == nil)
    }

    @Test func matchesCoreAudioUIDToAddress() {
        let out = AudioDevice(uid: "50-F3-51-B9-BA-C9:output", name: "AirPods Pro", transport: .bluetooth, inputChannels: 0, outputChannels: 2)
        let mic = AudioDevice(uid: "50-F3-51-B9-BA-C9:input", name: "AirPods Pro", transport: .bluetooth, inputChannels: 1, outputChannels: 0)
        #expect(BluetoothBattery.address(of: out) == "50F351B9BAC9")
        #expect(BluetoothBattery.address(of: mic) == "50F351B9BAC9")
        #expect(BluetoothBattery.address(of: Fixtures.speakers) == nil)
        let bare = AudioDevice(uid: "50:F3:51:B9:BA:C9", name: "Headset", transport: .bluetooth, inputChannels: 1, outputChannels: 2)
        #expect(BluetoothBattery.address(of: bare) == "50F351B9BAC9")
    }

    @Test func lowestIgnoresTheCase() {
        #expect(BatteryLevels(left: 40, right: 12, chargingCase: 3).lowest == 12)
        #expect(BatteryLevels(main: 55).lowest == 55)
    }

    @Test func spokenDescription() {
        #expect(BatteryLevels(left: 86, right: 87, chargingCase: 19).spokenDescription == "Battery: left 86%, right 87%, case 19%")
        #expect(BatteryLevels(main: 40).spokenDescription == "Battery 40%")
        #expect(BatteryLevels().spokenDescription == "")
    }
}
