import Observation
import ServiceManagement

/// Whether Steadio opens at login, via `SMAppService` (S-22).
///
/// Only works from a real app bundle (build/Steadio.app or, better,
/// /Applications), not from the bare binary in .build.
@MainActor
@Observable
final class LoginItem {
    private(set) var status = SMAppService.mainApp.status
    private(set) var lastError: String?

    var isEnabled: Bool { status == .enabled }

    /// macOS registered it but wants the user to allow it in
    /// System Settings → General → Login Items.
    var needsApproval: Bool { status == .requiresApproval }

    func set(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            lastError = nil
        } catch {
            lastError = "Couldn't change Open at Login: \(error.localizedDescription)"
        }
        refresh()
    }

    /// Re-read the status, which the user can change in System Settings.
    func refresh() {
        status = SMAppService.mainApp.status
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
