import AppKit
import SteadioCore
import SwiftUI

/// A brief panel near the bottom of the screen, like the volume HUD,
/// naming the output the shortcut switched to (S-61).
@MainActor
final class SwitchHUD {
    private var panel: NSPanel?
    private var hide: Task<Void, Never>?

    func show(_ device: AudioDevice) {
        let content = NSHostingView(rootView: HUDView(device: device))
        content.setFrameSize(content.fittingSize)
        let panel = self.panel ?? Self.makePanel()
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 120))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        // The panel is visual only; VoiceOver hears the switch instead.
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "Output: \(device.name)",
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        self.panel = panel

        hide?.cancel()
        hide = Task { [weak panel] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, let panel else { return }
            await NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel.animator().alphaValue = 0 }
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        return panel
    }
}

private struct HUDView: View {
    let device: AudioDevice

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol(for: device, role: .output))
                .font(.system(size: 22, weight: .medium))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Output").font(.caption).foregroundStyle(.secondary)
                Text(device.name).font(.headline).lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minWidth: 220, alignment: .leading)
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
