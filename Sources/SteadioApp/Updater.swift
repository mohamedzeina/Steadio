import AppKit
import Observation
import Sparkle

/// In-app updates with Sparkle (S-72).
///
/// Steadio checks `appcast.xml` in the repository once a day and offers a
/// new version when there is one. Updates are verified with the EdDSA
/// key in Info.plist, since the app isn't signed with a Developer ID.
/// Runs only inside a real Steadio.app: the bare binary in .build has no
/// Info.plist, so no feed, and Sparkle would complain.
@MainActor
@Observable
final class Updater: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private weak var state: AppState?
    /// Whether Sparkle has a window up that Steadio counted as open.
    @ObservationIgnored private var showing = false

    /// Whether updates work in this copy of Steadio.
    private(set) var isAvailable = false

    /// The daily check. Mirrors Sparkle's own setting, which it saves.
    var automaticallyChecks = false {
        didSet { controller?.updater.automaticallyChecksForUpdates = automaticallyChecks }
    }

    func start(state: AppState) {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        self.state = state
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        self.controller = controller
        isAvailable = true
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
    }

    /// "Check for Updates…": always answers, even when up to date.
    func checkNow() {
        willShowWindow()
        controller?.checkForUpdates(nil)
    }

    // MARK: Sparkle's windows in a menu bar app

    // Steadio has no window of its own up front, so let Sparkle show an
    // update it finds on its daily check, and make the app act like a
    // normal one while it's up (Dock, active window), as Settings does.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        willShowWindow()
    }

    func standardUserDriverWillFinishUpdateSession() {
        guard showing else { return }
        showing = false
        state?.windowClosed()
    }

    private func willShowWindow() {
        if !showing {
            showing = true
            state?.windowOpened()
        }
        NSApp.activate()
    }
}
