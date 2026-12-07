import Foundation
import IOKit
import IOKit.pwr_mgt

/// Whether a MacBook's lid is closed (S-43).
///
/// With the lid closed, Apple silicon and T2 Macs cut the built-in mic off
/// in hardware, while it still shows up as connected in CoreAudio. Steadio
/// treats it as unavailable then, so it falls back to the next mic.
public enum Lid {
    /// True when the lid is closed; false when open or on a Mac without
    /// a lid. Read from IOKit's power-management root domain.
    public static var isClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? Bool) ?? false
    }

    /// The UIDs that are unavailable while the lid is closed: the Mac's own
    /// mics. The speakers keep working, so they stay.
    public static func unavailableWhenClosed(_ devices: [AudioDevice]) -> Set<String> {
        Set(devices.filter { $0.transport == .builtIn && $0.supports(.input) }.map(\.uid))
    }
}

/// Calls back on the main queue when the lid opens or closes, using the
/// power-management root domain's clamshell notification.
public final class LidMonitor: @unchecked Sendable {
    private var port: IONotificationPortRef?
    private var notifier: io_object_t = IO_OBJECT_NULL
    private let onChange: @Sendable (Bool) -> Void

    public init(onChange: @escaping @Sendable (_ closed: Bool) -> Void) {
        self.onChange = onChange
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return }
        defer { IOObjectRelease(root) }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, messageType, _ in
            // kIOPMMessageClamshellStateChange = iokit_family_msg(sub_iokit_powermanagement, 0x100)
            guard messageType == 0xE003_4100, let context else { return }
            let monitor = Unmanaged<LidMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.onChange(Lid.isClosed)
        }, context, &notifier)
    }

    deinit {
        if notifier != IO_OBJECT_NULL { IOObjectRelease(notifier) }
        if let port { IONotificationPortDestroy(port) }
    }
}
