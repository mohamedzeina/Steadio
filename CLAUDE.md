# Steadio: notes for Claude Code

Steadio is a macOS menu bar app that keeps audio devices where the user wants them: device priority, mic pinning when AirPods connect, and context rules. See `README.md` for the product and `BACKLOG.md` for the plan. **`BACKLOG.md` is the source of truth for what's done and what's next.**

## Where we left off (2026-12-04)

- **Done:** M1 device layer, apart from the items below. `steadio list`, `defaults`, `set` and `watch` work against real CoreAudio. S-31 policy engine written, with tests. S-24 logo and app icon in `Design/`.
- **Waiting on Mohamed:**
  - Xcode 27.2 is installed, but its license isn't accepted: run `sudo xcodebuild -license accept`. Until then Xcode's `swift` refuses to run; build with `DEVELOPER_DIR=/Library/Developer/CommandLineTools swift build`. The CLT's `Testing.framework` is incomplete (no `lib_TestingInterop.dylib`), so `swift test` needs Xcode.
  - Manual check of S-13: run `.build/debug/steadio watch`, put the AirPods in their case and take them out, and confirm `+ connected` / `- disconnected` lines appear. Then tick S-13.
- **Next for Claude:**
  1. Once the license is accepted: run `swift test`, fix anything red, tick S-31. Then S-15 (tests for device matching and the fake), S-03 CI, S-04 app target (use `Design/AppIcon.iconset`), then M2.
  2. S-30 priority lists (persisting `Priorities`) can be written before that.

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
  - `CoreAudio/`: the real implementation (`CoreAudioSystem`), typed property wrappers, and the property listeners behind `events()`.
- `Sources/steadio`: the command-line tool (`main.swift`).

## Facts learned

- On macOS 26 a Bluetooth headset is **two devices**, `<address>:output` and `<address>:input`, sharing one name. Mic pinning only has to manage the `:input` one.
- An iPhone appears as an input device through Continuity (transport `continuityCamera`).
- CoreAudio fires several listener callbacks per change; `events()` deduplicates by comparing with the last value.
- macOS really does move output **and** input to AirPods when they're used, as seen during development. That's the core problem Steadio solves.
