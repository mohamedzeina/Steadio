import AppKit
import SteadioCore
import SwiftUI

/// A brief panel near the bottom of the screen, like the volume HUD,
/// naming the output the shortcut switched to (S-61).
@MainActor
final class SwitchHUD {
    private var panel: NSPanel?
    private var host: NSHostingView<HUDView>?
    private var hide: Task<Void, Never>?

    func show(_ device: AudioDevice) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        guard let host else { return }
        let view = HUDView(device: device)
        host.rootView = view

        // Steadio sizes the panel itself, once per show. Letting the
        // hosting view drive the window's size made AppKit loop on
        // layout until it threw (seen on macOS 27). Measured with a
        // view outside any window, so it reflects the new name at once.
        let size = NSHostingView(rootView: view).fittingSize
        var frame = NSRect(origin: .zero, size: size)
        if let screen = NSScreen.main {
            frame.origin = NSPoint(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 120)
        }
        panel.setFrame(frame, display: false)
        host.frame = NSRect(origin: .zero, size: size)
        // Through the animator, so a fade-out still running from the last
        // press is replaced rather than finishing at zero.
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        panel.animator().alphaValue = 1
        NSAnimationContext.endGrouping()
        panel.orderFrontRegardless()
        // The panel is visual only; VoiceOver hears the switch instead.
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "Output: \(device.name)",
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])

        hide?.cancel()
        hide = Task { [weak panel] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, let panel else { return }
            await NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel.animator().alphaValue = 0 }
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]

        // The hosting view sits in a plain container and only measures
        // itself: no min or max size pushed onto the window, which is
        // what looped, so the two can't fight over it.
        let host = NSHostingView(rootView: HUDView(device: nil))
        host.sizingOptions = [.intrinsicContentSize]
        let container = NSView()
        container.addSubview(host)
        panel.contentView = container
        self.host = host
        return panel
    }
}

struct HUDView: View {
    let device: AudioDevice?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: device.map { symbol(for: $0, role: .output) } ?? "speaker.wave.2")
                .font(.system(size: 22, weight: .medium))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Output").font(.caption).foregroundStyle(.secondary)
                Text(device?.name ?? "").font(.headline).lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minWidth: 220, alignment: .leading)
        .fixedSize()
        .modifier(HUDBackground())
    }
}

private struct HUDBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}
