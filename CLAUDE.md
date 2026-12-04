# Steadio: notes for Claude Code

Steadio is a macOS menu bar app that keeps audio devices where the user wants them: device priority, mic pinning when AirPods connect, and context rules. See `README.md` for the product and `BACKLOG.md` for the plan. **`BACKLOG.md` is the source of truth for what's done and what's next.**

## Where we left off (2026-12-04)

- **Done:** M0 and M1, apart from the S-13 manual check. CoreAudio device layer and `steadio` CLI, policy engine (S-31), tests (S-15, 33 passing), CI on GitHub Actions (S-03), logo (S-24), and a skeleton menu bar app (S-04), saved priority lists (S-30), the device menu (S-20).
- **Waiting on Mohamed:** manual check of S-13: run `.build/debug/steadio watch`, put the AirPods in their case and take them out, and confirm `+ connected` / `- disconnected` lines appear. Then tick S-13.
- **Next for Claude:** rest of M2: S-21 menu bar icon, S-22 launch at login, S-23 settings window.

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
  - `Settings.swift`: `Settings`, `SettingsStore` (JSON in Application Support) and priority-editing helpers.
  - `CoreAudio/`: the real implementation (`CoreAudioSystem`), typed property wrappers, and the property listeners behind `events()`.
- `Sources/steadio`: the command-line tool (`main.swift`).
- `Sources/SteadioApp`: the SwiftUI menu bar app. `scripts/bundle-app.sh` builds `build/Steadio.app` (Info.plist in `scripts/`, icon from `Design/`).
- `Tests/SteadioCoreTests`: Swift Testing tests, run with `swift test`. Shared devices in `Fixtures.swift`.
- `Design/`: icon sources and renders. Edit `make-logo.py` (geometry and colours in one place), then run `render-icons.sh`. `Steadio.icon` is the layered Icon Composer document.

## Facts learned

- On macOS 26 a Bluetooth headset is **two devices**, `<address>:output` and `<address>:input`, sharing one name. Mic pinning only has to manage the `:input` one.
- An iPhone appears as an input device through Continuity (transport `continuityCamera`).
- CoreAudio fires several listener callbacks per change; `events()` deduplicates by comparing with the last value.
- Icon Composer files: colours are written `extended-srgb:r,g,b,a` (see Xcode's template `icon.json`). `ictool` (inside Icon Composer.app) renders any appearance from the command line; `actool` compiles `.icon` into `Assets.car` but exits 0 on errors and needs absolute paths.
- Mohamed's icon style is Dark (`AppleIconAppearanceTheme = RegularDark`), so `NSWorkspace` icons on this Mac render the dark variant: black background. Use `ictool --rendition Default` to see the default look.
- macOS really does move output **and** input to AirPods when they're used, as seen during development. That's the core problem Steadio solves.
