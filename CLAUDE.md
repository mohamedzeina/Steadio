# Steadio: notes for Claude Code

Steadio is a macOS menu bar app that keeps audio devices where the user wants them: device priority, mic pinning when AirPods connect, and context rules. See `README.md` for the product and `BACKLOG.md` for the plan. **`BACKLOG.md` is the source of truth for what's done and what's next.**

## Where we left off (2026-12-04)

- **Done:** M1 device layer, apart from the items below. `steadio list`, `defaults`, `set` and `watch` work against real CoreAudio.
- **Waiting on Mohamed:**
  - Updating macOS, then installing Xcode (S-01). Until then only the Command Line Tools are available: `swift build` works, but `swift test` doesn't (no `Testing` or XCTest module).
  - Manual check of S-13: run `.build/debug/steadio watch`, put the AirPods in their case and take them out, and confirm `+ connected` / `- disconnected` lines appear. Then tick S-13.
- **Next for Claude:**
  1. S-31 policy engine: pure logic (connected devices + priorities → desired defaults). Can be written now; its tests wait for Xcode.
  2. Once Xcode is installed: S-15 tests (turn the fake-audio-system checks into Swift Testing tests), S-03 CI, S-04 app target, then M2.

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
