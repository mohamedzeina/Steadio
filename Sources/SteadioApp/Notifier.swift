import AppKit
import OSLog
import SteadioCore
import UserNotifications

private let log = Logger(subsystem: "io.github.mohamedzeina.steadio", category: "notifications")

/// Notifications when Steadio switches a device (S-60). Off unless
/// turned on in Settings → General.
@MainActor
@Observable
final class Notifier {
    enum Permission { case unknown, allowed, denied }

    private(set) var permission: Permission = .unknown
    @ObservationIgnored private let presenter = BannerPresenter()

    init() {
        center?.delegate = presenter
    }

    /// Notifications need a real app bundle; the bare binary in .build
    /// has none, and the notification center would crash it.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil
    }

    func refresh() async {
        guard let center else { return }
        let status = await center.notificationSettings().authorizationStatus
        log.notice("authorization status: \(status.rawValue, privacy: .public)")
        permission = switch status {
        case .authorized, .provisional: .allowed
        case .denied: .denied
        default: .unknown
        }
    }

    /// Ask macOS for permission; returns whether it was given.
    func requestPermission() async -> Bool {
        guard let center else { return false }
        let granted: Bool
        do {
            granted = try await center.requestAuthorization(options: [.alert])
            log.notice("authorization request answered: \(granted, privacy: .public)")
        } catch {
            log.error("authorization request failed: \(error.localizedDescription, privacy: .public)")
            granted = false
        }
        await refresh()
        return granted
    }

    /// "Output → AirPods Pro" with why, one notification per apply.
    func post(title: String, body: String) {
        guard let center, permission == .allowed else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        // A newer switch replaces the last one rather than piling up.
        let request = UNNotificationRequest(identifier: "switch", content: content, trigger: nil)
        center.add(request) { error in
            if let error { log.error("posting failed: \(error.localizedDescription, privacy: .public)") }
        }
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Shows banners even while Steadio is the active app (Settings open).
private final class BannerPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
