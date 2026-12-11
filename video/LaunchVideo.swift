// Steadio's launch video, drawn frame by frame with SwiftUI.
//
// Every frame is a SwiftUI view rendered by ImageRenderer, so the UI uses
// the real system font and SF Symbols. All UI text is the app's own wording
// (MenuPanel, RoleStatus, SettingsView, RulesView) and the site's copy.
// render.sh compiles this, writes the frames and joins them with ffmpeg.
//
// Direction: editorial minimal, in Steadio's own palette (white, grey, ink,
// one amber-orange accent used as an event). A virtual camera moves over a
// macOS desktop (the "world"); cuts land on the music's downbeats (90 BPM:
// a beat is 20 frames, a bar 80, with a downbeat on FIX).
//
// Beats (30 fps, 18 s):
//   0     wide desktop; AirPods connect; camera pushes in to the menu
//   24    Steadio's panel opens; output moves to the AirPods
//   54    macOS takes the mic too; the world goes grey
//   74    hard cut: close-up of the Input row and its warning
//   134   FIX: Steadio puts the mic back; the icon's orange arc sweeps,
//         colour returns (the palette impact)
//   214   pull back into Settings → Devices: the ranking
//   294   the Rules tab: a rule switches on
//   374   hard cut to the menu: a pick by hand
//   454   hard cut to the endcard

import AppKit
import SwiftUI

let fps = 30.0
let frameCount = 540
let canvas = CGSize(width: 960, height: 540) // rendered at 2x: 1920 x 1080
let world = CGSize(width: 1440, height: 810) // the desktop, in points
let baseScale = canvas.width / world.width

enum Beat {
    static let banner = 2.0, open = 24.0, output = 34.0, taken = 54.0, closeUp = 74.0
    static let fix = 134.0, settings = 214.0, rules = 294.0, pick = 374.0, end = 454.0
}

// MARK: Timing

func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { min(max(x, lo), hi) }
/// 0 before `start`, 1 after `start + length`.
func progress(_ f: Double, _ start: Double, _ length: Double) -> Double { clamp((f - start) / length) }
/// The one easing family: expo-out for entrances, cubic in-out for the camera.
func expoOut(_ t: Double) -> Double { t >= 1 ? 1 : 1 - pow(2, -10 * t) }
func inOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
func enter(_ f: Double, _ start: Double, _ length: Double = 12) -> Double { expoOut(progress(f, start, length)) }
func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
/// Overshoot and settle: only for the confirmation.
func settle(_ f: Double, _ start: Double) -> Double {
    let t = (f - start) / fps
    guard t > 0 else { return 0 }
    return exp(-6 * t) * sin(16 * t)
}

// MARK: Colours

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

let orange = Color(hex: 0xFF7A1A)
let amber = Color(hex: 0xFFC233)
let ink = Color(hex: 0x1D1D1F)
let muted = Color(hex: 0x6E6E73)
let secondaryInk = Color(hex: 0x3C3C43, alpha: 0.62)
let tileBlue = LinearGradient(colors: [Color(hex: 0x4BA3FF), Color(hex: 0x1F6FEB)], startPoint: .top, endPoint: .bottom)
let warningOrange = Color(hex: 0xFF9F0A)
let green = Color(hex: 0x34C759)

/// Two layered shadows, tight and wide, for floating UI.
extension View {
    func floating(_ strength: Double = 1) -> some View {
        shadow(color: .black.opacity(0.10 * strength), radius: 2, y: 1)
            .shadow(color: .black.opacity(0.16 * strength), radius: 28, y: 14)
    }
}

// MARK: The real UI, rebuilt

struct Device {
    let name: String
    let symbol: String
}

let speakers = Device(name: "MacBook Pro Speakers", symbol: "laptopcomputer")
let builtInMic = Device(name: "MacBook Pro Microphone", symbol: "laptopcomputer")
let airPods = Device(name: "AirPods Pro", symbol: "airpodspro")
let monitor = Device(name: "LG Monitor", symbol: "display")

struct Tile: View {
    let symbol: String
    var size: CGFloat = 26
    var gray = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(gray ? AnyShapeStyle(Color(hex: 0x8E8E93)) : AnyShapeStyle(tileBlue), in: Circle())
    }
}

/// One role's lines, as MenuPanel's RoleRow draws them.
struct RoleLines: View {
    let role: String
    let device: Device
    let detail: String
    var warning: String?

    var body: some View {
        HStack(spacing: 10) {
            Tile(symbol: device.symbol)
            VStack(alignment: .leading, spacing: 1) {
                Text(role).font(.system(size: 10)).foregroundStyle(secondaryInk)
                Text(device.name).font(.system(size: 13)).foregroundStyle(ink)
                Text(detail).font(.system(size: 10)).foregroundStyle(secondaryInk)
                if let warning {
                    Label {
                        Text(warning).foregroundStyle(secondaryInk)
                    } icon: {
                        Image(systemName: "waveform.badge.exclamationmark").foregroundStyle(warningOrange)
                    }
                    .font(.system(size: 10))
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(secondaryInk)
        }
        .padding(.horizontal, 8)
        .frame(height: Panel.rowHeight)
    }
}

/// A role changing from one state to the next.
struct RoleRow: View {
    let from: RoleLines
    let to: RoleLines
    let t: Double

    var body: some View {
        ZStack {
            from.opacity(1 - t).offset(y: -5 * t)
            to.opacity(t).offset(y: 5 * (1 - t))
        }
    }
}

/// Layout of the menu bar panel, in world points, so the camera can find its rows.
enum Panel {
    static let width = 330.0
    static let x = 1015.0, y = 40.0
    static let rowHeight = 66.0
    static let padding = 12.0, header = 22.0, gap = 8.0
    static var outputRow: CGPoint { CGPoint(x: x + width / 2, y: y + padding + header + gap + rowHeight / 2) }
    static var inputRow: CGPoint { CGPoint(x: x + width / 2, y: outputRow.y + rowHeight + 2) }
    static var inputTile: CGPoint { CGPoint(x: x + padding + 8 + 13, y: inputRow.y) }
    static var center: CGPoint { CGPoint(x: x + width / 2, y: 180) }
}

/// The menu bar panel: header, output, input, pause, Settings… and Quit.
struct MenuPanel: View {
    let output: RoleRow
    let input: RoleRow
    var inputGlow: Double = 0
    var inputScale: Double = 1

    var body: some View {
        VStack(alignment: .leading, spacing: Panel.gap) {
            HStack {
                Text("Steadio").font(.system(size: 13, weight: .bold)).foregroundStyle(ink)
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: 0x30D158)).frame(width: 7, height: 7)
                    Text("Active")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(secondaryInk)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.06), in: Capsule())
            }
            .padding(.horizontal, 6)
            .frame(height: Panel.header)
            VStack(spacing: 2) {
                output
                input
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(orange.opacity(0.16 * inputGlow)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(orange.opacity(0.75 * inputGlow), lineWidth: 1.2))
                    .scaleEffect(inputScale)
            }
            Divider().padding(.horizontal, 4)
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Pause for 1 hour").font(.system(size: 13)).foregroundStyle(ink)
                    Text("Let macOS choose for a while").font(.system(size: 10)).foregroundStyle(secondaryInk)
                }
                Spacer()
                Capsule().fill(Color.black.opacity(0.09)).frame(width: 34, height: 20)
                    .overlay(alignment: .leading) {
                        Circle().fill(.white).frame(width: 18, height: 18).padding(.leading, 1)
                            .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                    }
            }
            .padding(.horizontal, 6)
            Divider().padding(.horizontal, 4)
            HStack {
                Text("Settings…")
                Spacer()
                Text("Quit")
            }
            .font(.system(size: 13))
            .foregroundStyle(ink.opacity(0.85))
            .padding(.horizontal, 6)
        }
        .padding(Panel.padding)
        .frame(width: Panel.width)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xFBFBFD, alpha: 0.97)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.black.opacity(0.08), lineWidth: 0.6))
        .floating()
    }
}

/// The macOS menu bar, with Steadio's item showing the current output.
struct MenuBar: View {
    let steadioSymbol: String
    let open: Bool

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "apple.logo").font(.system(size: 14))
            Text("Finder").fontWeight(.bold)
            ForEach(["File", "Edit", "View", "Go", "Window", "Help"], id: \.self) { Text($0) }
            Spacer()
            Image(systemName: steadioSymbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(.black.opacity(open ? 0.1 : 0)))
                .frame(width: 34)
                .position(x: 17, y: 15).frame(width: 34, height: 30)
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Image(systemName: "switch.2")
            Text("Thu 11 Dec  9:41")
        }
        .font(.system(size: 13))
        .foregroundStyle(ink)
        .padding(.horizontal, 18)
        .frame(width: world.width, height: 30)
        .background(Color.white.opacity(0.72))
    }
}

/// macOS's banner when the AirPods connect.
struct ConnectedBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "airpodspro")
                .font(.system(size: 22))
                .foregroundStyle(ink)
                .frame(width: 40, height: 40)
                .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("AirPods Pro").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink)
                Text("Connected").font(.system(size: 12)).foregroundStyle(secondaryInk)
            }
            Spacer()
        }
        .padding(12)
        .frame(width: 330)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xFBFBFD, alpha: 0.95)))
        .floating(0.8)
    }
}

/// Settings, on the Devices tab (the output ranking) or the Rules tab.
struct SettingsWindow: View {
    let f: Double // frames since the window appeared

    static let frame = CGRect(x: 520, y: 190, width: 480, height: 312)

    var body: some View {
        let tab = enter(f, Beat.rules - Beat.settings, 10) // 0: Devices, 1: Rules
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(hex: UInt32($0))).frame(width: 12, height: 12) }
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            // The toolbar tabs, as SettingsView declares them.
            HStack(spacing: 4) {
                ForEach(Array([("gearshape", "General"), ("hifispeaker.2", "Devices"), ("list.bullet.rectangle", "Rules"),
                               ("clock.arrow.circlepath", "Activity"), ("info.circle", "About")].enumerated()), id: \.offset) { index, item in
                    VStack(spacing: 3) {
                        Image(systemName: item.0).font(.system(size: 17))
                        Text(item.1).font(.system(size: 10))
                    }
                    .foregroundStyle(ink.opacity(0.8))
                    .frame(width: 62, height: 46)
                    .background(alignment: .center) {
                        let selected = index == 1 ? 1 - tab : index == 2 ? tab : 0
                        RoundedRectangle(cornerRadius: 7).fill(.black.opacity(0.07 * selected))
                    }
                }
            }
            .padding(.bottom, 6)
            Divider()
            ZStack(alignment: .topLeading) {
                ranking.opacity(1 - tab)
                rules.opacity(tab)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: Self.frame.width, height: Self.frame.height)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xF6F6F8)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.black.opacity(0.1), lineWidth: 0.6))
        .floating()
    }

    var ranking: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(["Output", "Input"], id: \.self) { role in
                    Text(role).font(.system(size: 12, weight: .medium))
                        .frame(width: 80, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(role == "Output" ? 1 : 0)).floating(role == "Output" ? 0.3 : 0))
                }
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.06)))
            .frame(maxWidth: .infinity)
            VStack(spacing: 0) {
                ForEach(Array([(airPods, "In use"), (speakers, "Connected"), (monitor, "Not connected")].enumerated()), id: \.offset) { index, row in
                    let t = enter(f, 18 + Double(index) * 3, 12)
                    HStack(spacing: 10) {
                        Text("\(index + 1)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(secondaryInk).frame(width: 14)
                        Tile(symbol: row.0.symbol, size: 28, gray: row.1 == "Not connected")
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.0.name).font(.system(size: 13)).foregroundStyle(ink)
                            HStack(spacing: 4) {
                                if row.1 == "In use" { Circle().fill(Color(hex: 0x30D158)).frame(width: 6, height: 6) }
                                Text(row.1).font(.system(size: 10)).foregroundStyle(secondaryInk)
                            }
                        }
                        Spacer()
                        Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(secondaryInk)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 48)
                    .opacity(t)
                    .offset(y: 8 * (1 - t))
                    if index < 2 { Divider().padding(.leading, 62) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.07), lineWidth: 0.6))
        }
    }

    var rules: some View {
        let on = enter(f, Beat.rules - Beat.settings + 24, 6)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Rules").font(.system(size: 15, weight: .semibold)).foregroundStyle(ink)
            Text("Rules come before your ranking.").font(.system(size: 11)).foregroundStyle(secondaryInk)
            VStack(spacing: 0) {
                ruleRow(icon: AnyView(Image(systemName: "video.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(LinearGradient(colors: [Color(hex: 0x5AA0FF), Color(hex: 0x2D6BF0)], startPoint: .top, endPoint: .bottom),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))),
                        title: "When Zoom is running",
                        devices: "Output: AirPods Pro · Input: MacBook Pro Microphone", on: on)
                Divider().padding(.leading, 50)
                ruleRow(icon: AnyView(Image(systemName: "display")
                            .font(.system(size: 17))
                            .foregroundStyle(Color(hex: 0x0A84FF))
                            .frame(width: 30, height: 30)),
                        title: "When LG Monitor is connected",
                        devices: "Output: LG Monitor", on: 1)
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.07), lineWidth: 0.6))
        }
    }

    func ruleRow(icon: AnyView, title: String, devices: String, on: Double) -> some View {
        HStack(spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13)).foregroundStyle(ink)
                Text(devices).font(.system(size: 10)).foregroundStyle(secondaryInk)
            }
            Spacer(minLength: 4)
            Capsule().fill(on > 0.5 ? green : Color.black.opacity(0.09)).frame(width: 30, height: 18)
                .overlay(alignment: .leading) {
                    Circle().fill(.white).frame(width: 16, height: 16)
                        .padding(.leading, 1 + 12 * on)
                        .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                }
        }
        .padding(10)
    }
}

// MARK: The world: a desktop the camera moves over

/// The desktop picture: warm light in Steadio's amber, cooling to grey.
struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xFFE2BF), Color(hex: 0xF8ECE4), Color(hex: 0xE4E5EC)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(hex: 0xFFC98A, alpha: 0.55), .clear],
                           center: UnitPoint(x: 0.12, y: 0.05), startRadius: 0, endRadius: 900)
        }
    }
}

struct World: View {
    let f: Double

    var body: some View {
        let story = f < Beat.settings || f >= Beat.pick
        let panelOpen = (f >= Beat.open && f < Beat.settings + 30) || f >= Beat.pick
        let panelIn = f >= Beat.pick ? 1 : enter(f, Beat.open, 8)
        let depth = f >= Beat.pick ? 0 : enter(f, Beat.settings, 26) // Settings in focus, the panel behind

        ZStack(alignment: .topLeading) {
            Wallpaper().frame(width: world.width, height: world.height)

            if f >= Beat.settings, f < Beat.pick {
                let t = enter(f, Beat.settings + 4, 22)
                SettingsWindow(f: f - Beat.settings)
                    .scaleEffect(0.9 + 0.1 * t)
                    .blur(radius: 8 * (1 - t))
                    .opacity(t)
                    .offset(x: SettingsWindow.frame.minX, y: SettingsWindow.frame.minY)
            }

            if panelOpen {
                panel
                    .scaleEffect(0.97 + 0.03 * panelIn, anchor: .top)
                    .opacity(panelIn * (1 - 0.45 * depth))
                    .blur(radius: 5 * depth)
                    .offset(x: Panel.x, y: Panel.y)
            }

            if f < Beat.open {
                let t = enter(f, Beat.banner, 12) * (1 - progress(f, Beat.open - 6, 6))
                ConnectedBanner()
                    .offset(x: Panel.x + 40 * (1 - t), y: Panel.y)
                    .opacity(t)
            }

            MenuBar(steadioSymbol: f < Beat.output ? "laptopcomputer" : (f >= Beat.pick + 12 ? "display" : "airpodspro"),
                    open: panelOpen && story)
        }
        .frame(width: world.width, height: world.height, alignment: .topLeading)
    }

    @ViewBuilder var panel: some View {
        if f >= Beat.pick {
            let picked = enter(f, Beat.pick + 12, 8)
            MenuPanel(
                output: RoleRow(from: RoleLines(role: "Output", device: airPods, detail: "Top of your ranking"),
                                to: RoleLines(role: "Output", device: monitor, detail: "Your pick · until it disconnects"), t: picked),
                input: RoleRow(from: RoleLines(role: "Input", device: builtInMic, detail: "Top of your ranking"),
                               to: RoleLines(role: "Input", device: builtInMic, detail: "Top of your ranking"), t: 0))
        } else {
            let output = enter(f, Beat.output, 10)
            let glow = f < Beat.fix ? 0 : exp(-(f - Beat.fix) / 26)
            let input: RoleRow = f < Beat.fix
                ? RoleRow(from: RoleLines(role: "Input", device: builtInMic, detail: "Top of your ranking"),
                          to: RoleLines(role: "Input", device: airPods, detail: "Your ranking prefers MacBook Pro Microphone",
                                        warning: "Sound drops to call quality"),
                          t: enter(f, Beat.taken, 10))
                : RoleRow(from: RoleLines(role: "Input", device: airPods, detail: "Your ranking prefers MacBook Pro Microphone",
                                          warning: "Sound drops to call quality"),
                          to: RoleLines(role: "Input", device: builtInMic, detail: "Top of your ranking"),
                          t: enter(f, Beat.fix, 6))
            MenuPanel(
                output: RoleRow(from: RoleLines(role: "Output", device: speakers, detail: "#2 in your ranking"),
                                to: RoleLines(role: "Output", device: airPods, detail: "Top of your ranking"), t: output),
                input: input,
                inputGlow: glow,
                inputScale: 1 + 0.035 * settle(f, Beat.fix))
        }
    }
}

// MARK: Camera

/// Where the camera looks (a world point at the centre of the frame) and how close.
struct Shot {
    var x: Double, y: Double, scale: Double

    static func mix(_ a: Shot, _ b: Shot, _ t: Double) -> Shot {
        Shot(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t), scale: lerp(a.scale, b.scale, t))
    }

    /// Frames a world point at a screen position.
    static func framing(_ p: CGPoint, at screen: CGPoint, scale: Double) -> Shot {
        Shot(x: p.x - (screen.x - canvas.width / 2) / scale, y: p.y - (screen.y - canvas.height / 2) / scale, scale: scale)
    }
}

func camera(_ f: Double) -> Shot {
    let wide = Shot(x: world.width / 2, y: world.height / 2, scale: baseScale)
    let menu = Shot.framing(Panel.center, at: CGPoint(x: 650, y: 268), scale: 1.27)
    let closeUp = Shot.framing(Panel.inputRow, at: CGPoint(x: 480, y: 215), scale: 2.3)
    let settings = Shot.framing(CGPoint(x: SettingsWindow.frame.midX, y: SettingsWindow.frame.midY),
                                at: CGPoint(x: 640, y: 270), scale: 1.0)
    let rules = Shot.framing(CGPoint(x: SettingsWindow.frame.midX, y: SettingsWindow.frame.minY + 170),
                             at: CGPoint(x: 650, y: 250), scale: 1.15)
    let pick = Shot.framing(Panel.center, at: CGPoint(x: 650, y: 268), scale: 1.4)

    func drift(_ s: Shot, _ start: Double, _ amount: Double) -> Shot {
        var s = s
        s.scale *= 1 + amount * (f - start) / 80
        return s
    }

    switch f {
    case ..<44:
        return Shot.mix(wide, menu, inOut(progress(f, 4, 40)))
    case ..<Beat.closeUp:
        return drift(menu, 44, 0.02)
    case ..<(Beat.fix - 8):
        return drift(closeUp, Beat.closeUp, 0.025)
    case ..<Beat.fix: // anticipation: ease back a touch before the fix
        var s = drift(closeUp, Beat.closeUp, 0.025)
        s.scale *= 1 - 0.03 * inOut(progress(f, Beat.fix - 8, 8))
        return s
    case ..<Beat.settings:
        var s = drift(closeUp, Beat.closeUp, 0.025)
        s.scale *= 1.03 * (1 - 0.03 * (1 - expoOut(progress(f, Beat.fix, 6)))) // punch in on the fix
        return s
    case ..<(Beat.settings + 30):
        var from = drift(closeUp, Beat.closeUp, 0.025)
        from.scale *= 1.03
        return Shot.mix(from, settings, inOut(progress(f, Beat.settings, 30)))
    case ..<Beat.rules:
        return drift(settings, Beat.settings + 30, 0.015)
    case ..<Beat.pick:
        return Shot.mix(drift(settings, Beat.settings + 30, 0.015), rules, inOut(progress(f, Beat.rules, 26)))
    default:
        return drift(pick, Beat.pick, 0.02)
    }
}

/// Keeps the camera from looking past the desktop's edges.
func inside(_ s: Shot) -> Shot {
    let w = canvas.width / 2 / s.scale, h = canvas.height / 2 / s.scale
    return Shot(x: clamp(s.x, w, world.width - w), y: clamp(s.y, h, world.height - h), scale: s.scale)
}

// MARK: Overlays in screen space

struct Caption: View {
    let text: String
    var accent: String? // the one word in orange, once in the film
    var centered = false

    var body: some View {
        Group {
            if let accent, let range = text.range(of: accent) {
                Text(String(text[..<range.lowerBound])).foregroundStyle(ink)
                    + Text(accent).foregroundStyle(LinearGradient(colors: [orange, Color(hex: 0xF29100)], startPoint: .leading, endPoint: .trailing))
                    + Text(String(text[range.upperBound...])).foregroundStyle(ink)
            } else {
                Text(text).foregroundStyle(ink)
            }
        }
        .font(.system(size: 42, weight: .bold))
        .tracking(-0.6)
        .multilineTextAlignment(centered ? .center : .leading)
        .frame(width: centered ? 700 : 330, alignment: centered ? .center : .leading)
    }
}

/// The icon's orange arc, sweeping round the input row on the fix.
struct ArcSweep: View {
    let f: Double // frames since the fix

    var body: some View {
        let t = expoOut(clamp(f / 10))
        let radius = 30 + 90 * t
        Circle()
            .trim(from: 0, to: 0.78 * t)
            .stroke(AngularGradient(colors: [amber, orange, orange], center: .center),
                    style: StrokeStyle(lineWidth: 7 * (1 - 0.6 * t), lineCap: .round))
            .rotationEffect(.degrees(126))
            .frame(width: radius * 2, height: radius * 2)
            .opacity(1 - progress(f, 6, 14))
    }
}

struct Cursor: View {
    let f: Double // frames into the pick beat
    let target: CGPoint // screen point

    var body: some View {
        let t = inOut(progress(f, 0, 12))
        let press = f >= 12 ? exp(-(f - 12) / 4) : 0
        ZStack(alignment: .topLeading) {
            Circle().stroke(ink.opacity(0.35 * press), lineWidth: 2)
                .frame(width: 30 + 20 * (1 - press), height: 30 + 20 * (1 - press))
                .offset(x: -15 - 10 * (1 - press), y: -15 - 10 * (1 - press))
            Image(systemName: "cursorarrow")
                .font(.system(size: 30))
                .foregroundStyle(ink)
                .shadow(color: .white, radius: 0, x: 1, y: 1)
                .shadow(color: .white, radius: 0, x: -1, y: -1)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                .scaleEffect(1 - 0.12 * press, anchor: .topLeading)
        }
        .offset(x: lerp(target.x + 160, target.x, t), y: lerp(target.y + 120, target.y, t))
        .opacity(progress(f, 0, 4))
    }
}

struct Endcard: View {
    let f: Double
    let icon: NSImage

    var body: some View {
        ZStack {
            Wallpaper()
            VStack(spacing: 14) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 136, height: 136)
                    .floating(1.2)
                    .scaleEffect(0.88 + 0.12 * enter(f, 0, 18))
                    .opacity(enter(f, 0, 8))
                Text("Steadio")
                    .font(.system(size: 46, weight: .bold)).tracking(-0.6)
                    .foregroundStyle(ink)
                    .opacity(enter(f, 6, 12))
                    .offset(y: 8 * (1 - enter(f, 6, 14)))
                Text("Keeps your Mac's audio where you put it.")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(muted)
                    .opacity(enter(f, 12, 12))
                    .offset(y: 8 * (1 - enter(f, 12, 14)))
                Text("Free for Mac  ·  mohamedzeina.github.io/Steadio")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1A1206))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(LinearGradient(colors: [amber, orange], startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .padding(.top, 10)
                    .opacity(enter(f, 20, 12))
                    .offset(y: 8 * (1 - enter(f, 20, 14)))
            }
        }
        .frame(width: canvas.width, height: canvas.height)
    }
}

// MARK: The whole film

struct Frame: View {
    let f: Double
    let icon: NSImage

    func caption(_ text: String, accent: String? = nil, centered: Bool = false,
                 from start: Double, to end: Double, at point: CGPoint) -> some View {
        let t = enter(f, start, 14)
        let out = progress(f, end - 6, 6)
        return Caption(text: text, accent: accent, centered: centered)
            .opacity(t * (1 - out))
            .offset(y: 10 * (1 - t))
            .position(point)
    }

    var body: some View {
        let shot = inside(camera(f))
        let grey = f < Beat.taken || f >= Beat.fix ? 0 : enter(f, Beat.taken, 12)
        let left = CGPoint(x: 60 + 165, y: 270)
        let below = CGPoint(x: 480, y: 430)

        ZStack(alignment: .topLeading) {
            if f < Beat.end {
                World(f: f)
                    .saturation(1 - 0.85 * grey)
                    .scaleEffect(shot.scale, anchor: .topLeading)
                    .offset(x: canvas.width / 2 - shot.x * shot.scale, y: canvas.height / 2 - shot.y * shot.scale)

                // Close-ups: fade the rest of the panel out under the caption.
                if f >= Beat.closeUp, f < Beat.settings + 16 {
                    Rectangle()
                        .fill(LinearGradient(stops: [.init(color: Color(hex: 0xF7F7F9, alpha: 0), location: 0.5),
                                                     .init(color: Color(hex: 0xF7F7F9, alpha: 1), location: 0.68)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: canvas.width, height: canvas.height)
                        .opacity(1 - progress(f, Beat.settings, 16))
                }

                // The palette impact: a warm flash and the icon's arc.
                if f >= Beat.fix, f < Beat.fix + 24 {
                    Color(hex: 0xFFB347).opacity(0.16 * exp(-(f - Beat.fix) / 3))
                    let tile = Panel.inputTile
                    ArcSweep(f: f - Beat.fix)
                        .position(x: canvas.width / 2 + (tile.x - shot.x) * shot.scale,
                                  y: canvas.height / 2 + (tile.y - shot.y) * shot.scale)
                }

                caption("Your AirPods connect.", from: 4, to: 50, at: left)
                if f < Beat.closeUp {
                    caption("macOS takes your mic.", from: Beat.taken + 2, to: 300, at: left)
                } else {
                    caption("macOS takes your mic.", centered: true, from: Beat.closeUp - 14, to: Beat.fix - 6, at: below)
                }
                caption("Steadio puts it back.", accent: "back", centered: true, from: Beat.fix + 2, to: Beat.settings + 4, at: below)
                caption("Rank your devices once.", from: Beat.settings + 18, to: Beat.rules + 2, at: left)
                caption("Rules for apps and displays.", from: Beat.rules + 6, to: Beat.pick, at: left)
                caption("Your picks win.", from: Beat.pick + 2, to: Beat.end, at: left)

                if f >= Beat.pick {
                    let row = Panel.outputRow
                    Cursor(f: f - Beat.pick,
                           target: CGPoint(x: canvas.width / 2 + (row.x + 60 - shot.x) * shot.scale,
                                           y: canvas.height / 2 + (row.y - shot.y) * shot.scale))
                }
            } else {
                Endcard(f: f - Beat.end, icon: icon)
            }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .light)
    }
}

// MARK: Render

@MainActor
func render(to folder: String, icon: NSImage, only: [Int]?) throws {
    for frame in only ?? Array(0..<frameCount) {
        let renderer = ImageRenderer(content: Frame(f: Double(frame), icon: icon))
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(canvas)
        guard let image = renderer.cgImage else { throw NSError(domain: "render", code: frame) }
        let rep = NSBitmapImageRep(cgImage: image)
        let data = rep.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: String(format: "%@/%04d.png", folder, frame)))
    }
}

let args = CommandLine.arguments
guard args.count >= 3, let icon = NSImage(contentsOfFile: args[2]) else {
    print("usage: LaunchVideo <frames folder> <icon.png> [frame numbers…]")
    exit(1)
}
let only = args.count > 3 ? args.dropFirst(3).compactMap { Int($0) } : nil
try MainActor.assumeIsolated { try render(to: args[1], icon: icon, only: only) }
