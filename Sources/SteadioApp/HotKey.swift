import Carbon.HIToolbox
import SteadioCore

/// A system-wide keyboard shortcut (S-61). Carbon's hot keys work from
/// any app and, unlike event taps, need no Accessibility permission.
@MainActor
final class HotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init?(_ shortcut: CycleShortcut, action: @escaping () -> Void) {
        let modifiers: UInt32
        switch shortcut {
        case .off: return nil
        case .controlOptionO: modifiers = UInt32(controlKey | optionKey)
        case .controlOptionCommandO: modifiers = UInt32(controlKey | optionKey | cmdKey)
        }
        self.action = action

        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, &type, context, &handler)
        guard status == noErr else { return nil }

        let id = EventHotKeyID(signature: OSType(0x5354_4456), id: 1) // "STDV"
        guard RegisterEventHotKey(UInt32(kVK_ANSI_O), modifiers, id, GetApplicationEventTarget(), 0, &hotKey) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            // deinit still runs after a failed init; don't remove it twice.
            handler = nil
            return nil
        }
    }

    isolated deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
