# Steadio: notes for Claude Code

Steadio is a macOS menu bar app that keeps audio devices where the user wants them: device priority, mic pinning when AirPods connect, and context rules. See `README.md` for the product and `BACKLOG.md` for the plan. **`BACKLOG.md` is the source of truth for what's done and what's next.**

## Where we left off (2026-12-04)

- **Done:** M0 and M1 (S-13 verified with AirPods). CoreAudio device layer and `steadio` CLI, policy engine (S-31), tests (S-15; 53 passing overall), CI on GitHub Actions (S-03), logo (S-24), and a skeleton menu bar app (S-04), saved priority lists (S-30), the device menu (S-20), the menu bar icon (S-21), the settings window (S-23), Open at Login (S-22, needs a manual check), automatic switching (S-32), manual picks respected (S-34), flip-flop guard (S-41), ranking in Settings → Devices (S-33, checked with AirPods), lid-closed fallback (S-43, checked with the lid closed), call-quality explanation (S-42), ignore list (S-35), rules: model, app and display conditions, editor (S-50 to S-53, checked with AirPods), activity log (S-63), notifications (S-60, needs a manual check), cycle-outputs shortcut (S-61, needs a manual check).
- **Waiting on Mohamed:** S-22 check: from `build/Steadio.app`, turn on Open at Login in Settings → General, confirm Steadio appears in System Settings → General → Login Items, turn it off. S-60 check: turn on "Notify when switching" in Settings → General, allow notifications, connect AirPods: one notification with what moved and why. S-61 check: pick ⌃⌥O under "Cycle outputs" in Settings → General, press it: output moves to the next device and a panel names it.
- **Next for Claude:** M6: S-65 App Intents, S-64 accessibility, S-62 onboarding.

## Working agreements

- **Commits:** small and meaningful, one logical step each, conventional style (`feat(core): …`, `fix: …`, `docs: …`, `build: …`), referencing the backlog item (`(S-12)`). **No `Co-Authored-By` lines.** Tick the item in `BACKLOG.md` in the same commit. Push when a feature or milestone is done.
- **Every commit builds** (`swift build`), and tests pass once they exist.
- **Live audio checks must not disturb the user.** Record the current default first and restore exactly that value afterwards; never assume what it was. Prefer the alerts device (`set alerts …`) for live switch tests, and never change output or input while the user may be listening or on a call.

## Architecture

- `Sources/SteadioCore`: all logic, no UI.
  - `AudioDevice.swift`: `AudioDevice` (keyed by CoreAudio UID, since numeric IDs change across reboots), `Transport`, `DefaultDevices`, `DefaultRole` (output / input / systemOutput = "alerts").
  - `AudioSystem.swift`: the `AudioSystem` protocol and `AudioSystemEvent`. Everything that decides what to do works against this protocol.
  - `FakeAudioSystem.swift`: in-memory implementation for tests (`connect`, `disconnect`, `simulateSystemSwitch`, `setDefaultCalls`).
  - `DeviceMatching.swift`: `findDevice(query, in:, for:)` matches by UID, exact name, then unique part of a name, among devices that can fill the role.
  - `PolicyEngine.swift`: `Priorities` and `PolicyEngine.plan` (devices + priorities → `Plan`, with `changes(from:)`).
  - `DeviceMenuModel.swift`: `@Observable` state for the menu (devices, defaults, `select`), fed by `events()`.
  - `AutoSwitcher.swift`: applies the policy after device changes, wake and launch, debounced to land after macOS's own switch.
  - `Hardware/Lid.swift`: `Lid.isClosed` (IOKit `AppleClamshellState`) and `LidMonitor` (clamshell change notifications). With the lid closed the built-in mic is unavailable (S-43); `PolicyEngine.plan(…, unavailable:, current:)` skips it and falls back if it's still in use.
  - `BluetoothBattery.swift`: battery levels from `system_profiler`, matched to audio devices by Bluetooth address (UID `50-F3-…:output` ↔ address `50:F3:…`).
  - `CallQuality.swift`: whether the input is the mic of the headset playing the output (which drops playback to call quality, S-42).
  - `Rules.swift`: `Rule` (condition + optional output/input UID), `RuleContext` (running apps, displays), `[Rule].match`. Rules come before the ranking in `PolicyEngine.plan`.
  - `ActivityLog.swift`: recent switches and who made them (S-63), fed by the switcher's `onApply` / `onObserve` (`Sighting`) / `onBackOff`.
  - `RoleStatus.swift`: the menu's "what and why" line per role.
  - `DeviceSymbol.swift`: `symbolNames(forOutput:)`, the SF Symbols for the menu bar icon.
  - `Settings.swift`: `Settings` (including `ignored`, S-35), `SettingsStore` (JSON in Application Support) and priority-editing helpers.
  - `CoreAudio/`: the real implementation (`CoreAudioSystem`), typed property wrappers, and the property listeners behind `events()`.
- `Sources/steadio`: the command-line tool (`main.swift`).
- `Sources/SteadioApp`: the SwiftUI menu bar app (`AppState.swift` owns the shared models, settings, the switcher and which Settings tab/role to show; `MenuPanel.swift` is the menu bar panel (`.menuBarExtraStyle(.window)`); `DeviceViews.swift` shared device tiles; `SteadioApp.swift` scenes and the menu bar icon, `SettingsView.swift`, `RulesView.swift` (Rules tab and editor sheet), `ActivityView.swift` (Activity tab), `RuleContextMonitor.swift` (running apps and external displays), `Notifier.swift` (S-60), `HotKey.swift` and `SwitchHUD.swift` (S-61), `LoginItem.swift`). A menu bar app isn't active, so opening Settings must raise the window itself (see `SettingsButton`). `scripts/bundle-app.sh` builds `build/Steadio.app` (Info.plist in `scripts/`, icon from `Design/`).
- `Tests/SteadioCoreTests`: Swift Testing tests, run with `swift test`. Shared devices in `Fixtures.swift`.
- `Design/`: icon sources and renders. Edit `make-logo.py` (geometry and colours in one place), then run `render-icons.sh`. `Steadio.icon` is the layered Icon Composer document.

## Facts learned

- On macOS 26 a Bluetooth headset is **two devices**, `<address>:output` and `<address>:input`, sharing one name. Mic pinning only has to manage the `:input` one.
- An iPhone appears as an input device through Continuity (transport `continuityCamera`).
- CoreAudio fires several listener callbacks per change; `events()` deduplicates by comparing with the last value.
- SwiftPM writes the deployment target (14.0) as the binary's SDK version, and macOS gives apps "built" against an SDK older than 26 the old pre-Liquid Glass look. `bundle-app.sh` stamps the real SDK in with `vtool -set-build-version`. Check with `vtool -show-build`.
- System Events can't open a window-style `MenuBarExtra` (click and AXPress do nothing); a real `CGEvent` click on the status item does. Find it with `get {position, size} of menu bar item 1 of menu bar 2`.
- AirPods battery: `system_profiler SPBluetoothDataType -json` gives `device_batteryLevelLeft/Right/Case` (and `Main` for other headphones) under `device_connected`. Values are localized: "%98" on this Mac, "98%" elsewhere.
- Icon Composer files: colours are written `extended-srgb:r,g,b,a` (see Xcode's template `icon.json`). `ictool` (inside Icon Composer.app) renders any appearance from the command line; `actool` compiles `.icon` into `Assets.car` but exits 0 on errors and needs absolute paths.
- Mohamed's icon style is Dark (`AppleIconAppearanceTheme = RegularDark`), so `NSWorkspace` icons on this Mac render the dark variant: black background. Use `ictool --rendition Default` to see the default look.
- A menu-bar-only (`.accessory`) app's Settings window stays inactive (grey traffic lights). `SettingsView` switches to `.regular` while it's open and back on close.
- When AirPods connect, macOS moves output, input **and alerts** to them in the same second (seen with `steadio watch`, S-13), and moves all three back on disconnect. That's the core problem Steadio solves.
