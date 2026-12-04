import AppKit
import CoreGraphics
import SteadioCore

/// Keeps a `RuleContext` up to date: which apps are running (S-51) and
/// which external displays are connected (S-52).
@MainActor
@Observable
final class RuleContextMonitor {
    struct App: Identifiable, Hashable {
        let bundleID: String
        let name: String
        var id: String { bundleID }
    }

    struct Display: Identifiable, Hashable {
        /// Vendor, model and serial number: stable across reboots and
        /// ports, unlike CoreGraphics' display IDs.
        let id: String
        let name: String
    }

    private(set) var apps: [App] = []
    private(set) var displays: [Display] = []
    var context: RuleContext {
        RuleContext(runningApps: Set(apps.map(\.bundleID)), displays: Set(displays.map(\.id)))
    }

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var onChange: (() -> Void)?

    /// Start watching; `onChange` runs after each change.
    func start(onChange: @escaping () -> Void) {
        guard observers.isEmpty else { return }
        self.onChange = onChange
        refresh()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
    }

    private func refresh() {
        let before = context
        apps = Self.runningApps()
        displays = Self.externalDisplays()
        if context != before { onChange?() }
    }

    /// Apps with a Dock presence, sorted by name; background helpers
    /// would only clutter the rule editor.
    static func runningApps() -> [App] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> App? in
                guard let id = app.bundleIdentifier, seen.insert(id).inserted else { return nil }
                return App(bundleID: id, name: app.localizedName ?? id)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func externalDisplays() -> [Display] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let display = CGDirectDisplayID(number.uint32Value)
            guard CGDisplayIsBuiltin(display) == 0 else { return nil }
            let id = "\(CGDisplayVendorNumber(display))-\(CGDisplayModelNumber(display))-\(CGDisplaySerialNumber(display))"
            return Display(id: id, name: screen.localizedName)
        }
    }

    /// The bundle ID and name of an app the user picks in a file panel,
    /// for apps that aren't running yet.
    static func chooseApp() -> App? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url,
              let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return App(bundleID: id, name: name)
    }
}
