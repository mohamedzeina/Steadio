import Foundation
import Observation
import SteadioCore

/// Battery levels of connected Bluetooth audio devices, read from
/// `system_profiler` (about 0.1 s) off the main thread.
@MainActor
@Observable
final class BatteryMonitor {
    private(set) var levels: [String: BatteryLevels] = [:]
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var reading = false

    func levels(for device: AudioDevice?) -> BatteryLevels? {
        device.flatMap(BluetoothBattery.address).flatMap { levels[$0] }
    }

    /// Read now, then every minute while `shouldPoll` says a Bluetooth
    /// audio device is connected.
    func start(shouldPoll: @escaping @MainActor () -> Bool) {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                if shouldPoll() { await self?.refresh() } else { self?.levels = [:] }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func refresh() async {
        guard !reading else { return }
        reading = true
        defer { reading = false }
        let data = await Task.detached(priority: .utility) { Self.runSystemProfiler() }.value
        if let data { levels = BluetoothBattery.parse(data) }
    }

    private nonisolated static func runSystemProfiler() -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? data : nil
        } catch {
            return nil
        }
    }
}
