import Foundation

/// Battery levels of a Bluetooth audio device, in percent. AirPods report
/// left, right and case; most other headphones a single `main` level.
public struct BatteryLevels: Sendable, Equatable {
    public var left: Int?
    public var right: Int?
    public var chargingCase: Int?
    public var main: Int?

    public init(left: Int? = nil, right: Int? = nil, chargingCase: Int? = nil, main: Int? = nil) {
        self.left = left
        self.right = right
        self.chargingCase = chargingCase
        self.main = main
    }

    public var isEmpty: Bool { left == nil && right == nil && chargingCase == nil && main == nil }

    /// For VoiceOver: "Battery: left 86%, right 87%, case 19%".
    public var spokenDescription: String {
        let parts = [("left", left), ("right", right), ("battery", main), ("case", chargingCase)]
            .compactMap { name, level in level.map { "\(name) \($0)%" } }
        guard !parts.isEmpty else { return "" }
        return main != nil && left == nil && right == nil
            ? "Battery \(main!)%" + (chargingCase.map { ", case \($0)%" } ?? "")
            : "Battery: " + parts.joined(separator: ", ")
    }

    /// The lowest level among the buds (or the single level), for warnings.
    public var lowest: Int? { [left, right, main].compactMap { $0 }.min() }
}

/// Reads battery levels from `system_profiler SPBluetoothDataType -json`.
///
/// There's no public API for AirPods battery levels; this is the same data
/// the Sound menu shows, from a tool that ships with macOS. Keys look like
/// `device_batteryLevelLeft`, values like "98%" or, in some regions, "%98".
public enum BluetoothBattery {
    /// Levels by normalized Bluetooth address (see `address(of:)`).
    public static func parse(_ json: Data) -> [String: BatteryLevels] {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [:] }
        var result: [String: BatteryLevels] = [:]
        for section in sections {
            for devices in (section["device_connected"] as? [[String: Any]]) ?? [] {
                for case let info as [String: Any] in devices.values {
                    guard let address = (info["device_address"] as? String).flatMap(normalize) else { continue }
                    let levels = BatteryLevels(
                        left: percent(info["device_batteryLevelLeft"]),
                        right: percent(info["device_batteryLevelRight"]),
                        chargingCase: percent(info["device_batteryLevelCase"]),
                        main: percent(info["device_batteryLevelMain"])
                    )
                    if !levels.isEmpty { result[address] = levels }
                }
            }
        }
        return result
    }

    /// The Bluetooth address behind a CoreAudio device, normalized: UIDs
    /// look like `50-F3-51-B9-BA-C9:output`, Bluetooth addresses like
    /// `50:F3:51:B9:BA:C9`; both become `50F351B9BAC9`.
    public static func address(of device: AudioDevice) -> String? {
        guard device.transport.isBluetooth else { return nil }
        var uid = Substring(device.uid)
        for suffix in [":output", ":input"] where uid.lowercased().hasSuffix(suffix) {
            uid = uid.dropLast(suffix.count)
        }
        return normalize(String(uid))
    }

    static func normalize(_ address: String) -> String? {
        let hex = address.uppercased().filter { $0.isHexDigit }
        return hex.count == 12 ? hex : nil
    }

    static func percent(_ value: Any?) -> Int? {
        if let number = value as? Int { return (0...100).contains(number) ? number : nil }
        guard let text = value as? String else { return nil }
        let digits = text.filter(\.isNumber)
        guard let number = Int(digits), (0...100).contains(number) else { return nil }
        return number
    }
}
