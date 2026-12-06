import AppKit
import SteadioCore
import SwiftUI

/// Settings → Activity (S-63): recent switches and who made them.
struct ActivityTab: View {
    let state: AppState
    @State private var copied = false

    var body: some View {
        let entries = state.activity.entries
        Form {
            Section {
                if entries.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 30)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing yet")
                            Text("Switches show up here as they happen: Steadio's, macOS's and yours.")
                                .fixedSize(horizontal: false, vertical: true)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(entries) { entry in
                    ActivityRow(entry: entry)
                }
            } header: {
                Text("Recent")
            } footer: {
                Text("Kept until Steadio quits. Copy it into a bug report if Steadio does something unexpected.")
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("Clear", role: .destructive) { state.clearActivity() }
                        .disabled(entries.isEmpty)
                    Spacer()
                    Button(copied ? "Copied" : "Copy as Text", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report(), forType: .string)
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copied = false
                        }
                    }
                    .modernButtonStyle()
                    .disabled(entries.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The log plus what's needed to make sense of it.
    private func report() -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let devices = state.menu.devices
            .map { "  \($0.name)  \($0.transport)  \($0.uid)" }
            .joined(separator: "\n")
        return """
        Steadio \(version), macOS \(os)
        Devices:
        \(devices)

        \(state.activity.text())
        """
    }
}

private struct ActivityRow: View {
    let entry: ActivityLog.Entry

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if entry.isSteadio, let glyph = Self.glyph {
                    // Steadio's own knob for its switches.
                    Image(nsImage: glyph).renderingMode(.template)
                } else {
                    Image(systemName: symbol).font(.body.weight(.medium))
                }
            }
            .foregroundStyle(entry.isSteadio ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(width: 30)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.title).lineLimit(1)
                Text(entry.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(entry.date.formatted(date: .omitted, time: .standard))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 1)
        .accessibilityElement(children: .combine)
    }

    private static let glyph = Bundle.main.image(forResource: "MenuBarGlyph")

    private var symbol: String {
        switch entry.kind {
        case .steadio: "dial.medium"
        case .failed: "exclamationmark.triangle"
        case .macOS: "apple.logo"
        case .you: "hand.point.up.left"
        case .unknown: "questionmark.circle"
        case .backedOff: "pause.circle"
        }
    }
}
