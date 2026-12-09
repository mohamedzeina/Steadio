# Steadio backlog

The plan for building Steadio, from first CoreAudio call to a public release. Each milestone ends with something usable. Items have IDs (`S-12`) so commits and issues can refer to them.

Status: `[ ]` to do · `[~]` in progress · `[x]` done

## Now / next / later

- **Now:** M0 and M1 are done. Tests (S-15), CI (S-03), the app target (S-04), the policy engine (S-31) and the logo (S-24) are done. Priority lists (S-30) are saved. The device menu (S-20) works. The menu bar icon follows the output (S-21). Open at Login (S-22) works; the settings window (S-23) is in. Priorities apply automatically (S-32) and can be ranked in Settings (S-33). Manual picks are respected (S-34). The flip-flop guard is in (S-41), the lid-closed fallback (S-43) and the call-quality explanation (S-42), which completes M4 mic pinning (S-40). Devices can be ignored (S-35). Rules work (S-50 to S-53, checked by hand). M6: the activity log (S-63) is done; notifications (S-60) and the cycle-outputs shortcut (S-61) are in, checked by hand. Accessibility is in (S-64). First-run setup (S-62) is in. M7: the README (S-73) is done, MIT licensed; free unsigned releases (S-70); v0.1.0 is out (S-71). Next: M7 release decisions; S-65 waits on an Xcode project.
- **Next:** M6 polish.
- **Later:** M6 polish, M7 release.

## Scope

**In scope:** choosing which input and output devices macOS uses, automatically, and keeping them that way.

**Out of scope:**
- Per-app audio routing ("Spotify to speakers, Zoom to headset"). That needs a virtual audio driver, like SoundSource uses, which is a different and much bigger project.
- Volume boosting, EQ and audio effects.
- iPhone or iPad versions.

## Architecture

```
SteadioApp (SwiftUI MenuBarExtra)     steadio (command-line tool)
            \                            /
             SteadioCore (Swift package)
             ├── Models: Device, Direction, Priorities, Rules
             ├── PolicyEngine: devices + settings → desired defaults   (pure, fully tested)
             └── AudioSystem protocol
                   ├── CoreAudioSystem: real CoreAudio
                   └── FakeAudioSystem: for tests
```

The policy engine never touches CoreAudio. It takes "these devices are connected, these are the settings" and returns "these should be the defaults". That keeps the hard logic testable without real hardware.

## Known risks

These shape the plan. Each has an item below.

- **Fighting macOS.** When AirPods connect, macOS switches to them. If Steadio switches back, and something switches again, the two can flip-flop. Steadio needs debouncing and a limit on how often it reverts (S-41).
- **Telling automatic changes from the user's own.** If you pick a device yourself in Control Center, Steadio should respect it, not undo it. CoreAudio doesn't say who made a change, so this needs a heuristic, such as "a change within a few seconds of a device connecting is automatic" (S-34). This needs a spike before it's built.
- **Device identity.** CoreAudio device IDs change between reboots and reconnects. Settings must be keyed by the device's UID (`kAudioDevicePropertyDeviceUID`) (S-10).
- **Virtual and aggregate devices.** Zoom, Teams, BlackHole and Loopback add virtual devices. They should be listed separately or hideable, so priorities aren't cluttered (S-10).
- **Wi-Fi rules need Location permission.** Since macOS 14, reading the Wi-Fi network name requires Location Services. Wi-Fi rules are a stretch goal for that reason (S-54).
- **Distribution costs money.** Notarized apps that open without warnings need the Apple Developer Program ($99/year). The free path is unsigned GitHub releases. Since macOS 15, right-click → Open no longer works for those: people allow the app once in System Settings → Privacy & Security → Open Anyway. S-70 chose the free path.

## M0 Foundation

- [x] **S-01 Install Xcode** (Mohamed). Xcode 27.2, license accepted. Free from the Mac App Store. Needed for tests (Swift Testing isn't in the Command Line Tools), the app target, signing and Instruments.
- [x] **S-02 Package layout.** `Package.swift` with the `SteadioCore` library and the `steadio` executable; `swift build` works with the Command Line Tools.
- [x] **S-03 CI.** GitHub Actions on a macOS runner (free for public repos): build and test on every push and pull request.
- [x] **S-04 App target.** Menu-bar-only app (`MenuBarExtra`, no Dock icon) that depends on `SteadioCore`.
  - *Decision:* a SwiftPM executable target (`SteadioApp`) instead of an Xcode project, so it builds with `swift build` in CI and there's no `.xcodeproj` to merge. `scripts/bundle-app.sh` wraps it into `build/Steadio.app` with `scripts/Info.plist` (`LSUIElement`) and the icon, ad-hoc signed. Open `Package.swift` in Xcode to edit and debug it.

## M1 Device layer (CoreAudio)

Done when `steadio watch` shows devices connecting and disconnecting live, and `steadio set` changes the defaults.

- [x] **S-10 List devices.** Name, UID, input/output, channel counts, transport type (built-in, USB, Bluetooth, HDMI/DisplayPort, AirPlay, virtual, aggregate). Accept: `steadio list` matches what Sound settings shows, plus transport.
  - *Finding:* on macOS 26, Bluetooth headsets show up as **two devices**, `<address>:output` and `<address>:input`, each with its own UID. "The AirPods" in the UI therefore maps to two UIDs, and mic pinning (M4) only has to manage the `:input` one. An iPhone also appears as a mic through Continuity.
- [x] **S-11 Read the current defaults** for output, input and system sounds (alerts).
- [x] **S-12 Set the defaults.** Accept: `steadio set output <name or UID>` switches output and Sound settings reflects it.
- [x] **S-13 Watch for changes.** Device list changes and default-device changes as an `AsyncStream`, built on CoreAudio property listeners. Accept: `steadio watch` prints connect/disconnect and default changes within a second.
  - *Verified* with AirPods Pro: both halves connect and disconnect, and macOS moves output, input **and alerts** to them, all within the same second. On disconnect all three move back to the built-in devices.
- [x] **S-14 `AudioSystem` protocol and fake.** Everything above sits behind a protocol, with a fake implementation for tests.
- [x] **S-15 Tests** for device matching and the fake audio system.

## M2 Menu bar MVP

Done when Steadio can replace the Sound menu for everyday switching.

- [x] **S-20 Device menu.** Outputs and inputs listed with the current one checked; click to switch. Virtual devices go in a submenu. Backed by `DeviceMenuModel` in SteadioCore, tested with the fake.
- [x] **S-21 Menu bar icon** that reflects the current output (speaker, headphones, AirPods, display). By default it shows Steadio's knob (`Design/MenuBarGlyph*.png`, a template image), since macOS already shows its own AirPods icon and a device picture duplicated it. Settings → General can switch to "Current output", where `symbolNames(forOutput:)` picks SF Symbols by name, then transport.
- [x] **S-22 Launch at login** with `SMAppService`. Checked by hand: Steadio appears in System Settings → General → Login Items.
  - *Status:* "Open at Login" toggle in Settings → General (`LoginItem.swift`; kept out of the menu, which is for everyday switching), showing the real status and a link to System Settings when macOS wants approval.
- [x] **S-23 Settings window** skeleton (General, Devices, Rules, About). General has Open at Login; Devices lists connected hardware and what's in use (ranking arrives with S-33); Rules is a placeholder; About shows the icon, version and repo.
- [x] **S-26 Battery levels** for AirPods and other Bluetooth headphones on the panel's device card (left, right, case; plain grey like the Sound menu, red only for an earbud at 10% or less, never for the case). No public API exists; `BluetoothBattery` parses `system_profiler SPBluetoothDataType -json` (~0.1 s), refreshed when the panel opens and every minute while a Bluetooth device is connected. The format is undocumented, so a change in it only hides the levels.
- [x] **S-24 Logo and app icon.** A hi-fi knob set to a chosen position, its amber arc lit up to there: you choose where audio goes and it stays set. `Design/make-logo.py` writes the flat `icon.svg` (for `Steadio.icns`, macOS 14 and 15, and the README), the layered Icon Composer `Steadio.icon` (Liquid Glass on macOS 26 and later) and `glyph.svg`. `render-icons.sh` renders the PNGs, the `.icns` and `preview.png` (all six macOS 27 appearances, via Xcode's `ictool`); `scripts/bundle-app.sh` compiles `Steadio.icon` into `Assets.car`.

## M3 Device priority

Done when unplugging and replugging devices always lands on your top-ranked available device.

- [x] **S-30 Priority lists.** Ranked device UIDs for output and for input, saved between launches; disconnected devices stay in the list, shown as offline.
  - `Settings` (priorities + last-known device names) saved by `SettingsStore` to `~/Library/Application Support/Steadio/settings.json`. `Settings.ranked(_:connected:)` gives the rows the UI shows, offline ones included; `Priorities.move` follows SwiftUI's `onMove` for S-33.
- [x] **S-31 Policy engine.** Pure function: connected devices + priorities → desired defaults. Fully unit tested, including empty lists, unknown devices and ties.
- [x] **S-32 Apply automatically** on device connect/disconnect, wake from sleep and launch, debounced so a burst of changes applies once.
  - `AutoSwitcher` waits until things are quiet for 1.5 s after a device change, since macOS switches defaults *after* the device appears and would undo an earlier switch. A default changing on its own (no device change) is left alone until S-34. Tested with the fake; does nothing until devices are ranked (S-33).
- [x] **S-33 Drag-to-reorder UI** in Settings → Devices.
  - *Status:* Output/Input lists with drag to reorder, remove, offline devices dimmed, and an "Add" list of connected unranked devices; changes save and apply at once. Checked by hand with AirPods and the speakers. Devices can only be added while connected.
- [x] **S-34 Respect manual choices.** Spike first: can a change made by the user be told apart from one macOS makes? Then implement "your manual pick wins until that device disconnects".
  - *Finding:* CoreAudio never says who changed a default. `AutoSwitcher` tells them apart by timing: a change while settling (after a device change, wake or launch) is macOS's; a change Steadio asked for is its own echo; anything else is a manual pick, which wins over the ranking until that device disconnects, the user clicks "Use My Ranking", or the ranking is edited. `steadio watch` now prints milliseconds to check the 1.5 s settle window against real devices.
- [x] **S-35 Ignore list** for devices that should never be chosen automatically (e.g. a monitor's speakers). Settings → Devices: "Never Use Automatically" in a row's … or right-click menu; a "Never Used" section with Allow. Per role; an ignored device leaves the ranking, and if macOS switches to it Steadio moves to a stand-in. Choosing it by hand still works.

## M4 Mic pinning

The feature most people want: keep a good mic when AirPods connect.

- [x] **S-40 Pin the input.** When macOS switches the input to a Bluetooth headset, switch it back to the pinned mic. Done by ranking the Mac's mic in Settings → Devices → Input: the switcher puts it back after macOS moves to the AirPods (test `airPodsConnectingEndsWithThePinnedMic`, confirmed live with AirPods).
- [x] **S-41 Flip-flop guard.** Stop reverting after N times in a minute, back off, and say so in the menu instead of fighting forever. Tested with the fake audio system.
  - `AutoSwitcher.Guard`: after 3 corrections of one role within 60 s, that role is left alone for 5 minutes, then retried. The panel says "Something keeps switching this · retrying at …" with Try Again. Tested with an injected clock.
- [x] **S-42 Explain the benefit** in the UI: keeping the AirPods mic off keeps AirPods in high-quality playback mode, since using their mic drops playback to low-quality call audio. Settings → Devices → Input explains it; the menu warns "Sound drops to call quality" when the headset's own mic is in use and you didn't rank or pick it (`CallQuality`).
- [x] **S-43 Fallback.** Allow the headset mic when no other mic is available (e.g. the laptop lid is closed). With the lid closed the built-in mic counts as unavailable: Steadio uses the next ranked mic, or, if the dead mic is still in use, a stand-in (a connected mic before the iPhone before virtual devices). Checked by hand with the lid closed.

## M5 Rules

Done when "when Zoom is running, use the headset" works.

- [x] **S-50 Rule model.** Condition → which device to use; rules take precedence over priorities; first matching rule wins.
  - `Rule` (condition, optional output and input device), `RuleContext` (running apps, displays). Per role, the first enabled matching rule whose device is connected wins; otherwise the ranking. Rules beat the ignore list but not a dead device or a manual pick. Alerts stay with the ranking. Saved in `Settings.rules`.
- [x] **S-51 Condition: app running** (`NSWorkspace` launch/quit notifications). `RuleContextMonitor` tracks apps with a Dock presence by bundle ID; launches and quits re-apply at once (`AutoSwitcher.contextChanged`), only while rules exist.
- [x] **S-52 Condition: display connected** (e.g. at the desk → desk speakers). External screens are identified by vendor, model and serial number (stable across reboots and ports), refreshed on `didChangeScreenParametersNotification`.
- [x] **S-53 Rule editor UI.** Settings → Rules lists rules (app icon or display, "When … is running", the devices), with an on/off switch, reorder, edit and delete. "Add Rule…" opens a sheet: an app (running, or any app via Other…) or a connected display, then Output and Input ("Don't change" leaves a role to the ranking). Checked by hand: an app rule moves output and input to the AirPods, and back when the app quits.
- [-] **S-54 Condition: Wi-Fi network** (stretch; needs Location permission). *Skipped:* reading the network name needs Location Services, an odd ask for an audio app, and "a display is connected" covers most places. Revisit if someone needs home vs office without a display.
- [x] **S-55 "Why this device?"** The menu says which rule or priority chose the current device. Builds trust and makes bugs easy to report.
  - *Status:* the menu now leads with what Steadio is keeping and why (`RoleStatus`: "Your #1 of 2", "macOS's choice", "Your #1 available is …", "paused"), plus Pause for 1 Hour; manual switching moved to submenus, since the Sound menu covers it. Rules come with M5. Rules now show too ("Rule · Zoom is running"), as do manual picks, stand-ins and back-offs; Settings → Activity (S-63) keeps the history.

## M6 Polish

- [x] **S-60 Optional notifications** when Steadio switches a device. Settings → General → "Notify when switching" (off by default) asks macOS for permission. Each apply posts one notification in plain words (`SwitchNotice`): "Using MacBook Pro Microphone for input / macOS switched to AirPods Pro. MacBook Pro Microphone is first in your ranking.", or the rule ("Zoom is running, so your rule applies"), or a stand-in; plus one when the flip-flop guard backs off. Only Steadio's own switches notify. Checked by hand.
- [x] **S-61 Keyboard shortcut** to cycle outputs. Settings → General → "Cycle outputs": Off, ⌃⌥O or ⌃⌥⌘O (Carbon hot key, no permission needed). Order: connected ranked outputs, then the rest, skipping ignored ones (`OutputCycle`). Counts as your pick; a glass panel near the bottom of the screen names the new output. Checked by hand. The panel once crashed the app with a layout loop; it now sizes itself by hand.
- [x] **S-62 First-run onboarding:** pick your main output and mic in under a minute.
- [x] **S-63 Diagnostics:** a log of recent switches and why, exportable for bug reports. Settings → Activity lists the last 200 changes (Steadio's with the reason, macOS's, yours, back-offs) until Steadio quits; Copy as Text adds the version, macOS and devices. `ActivityLog` in core; the switcher reports via `onApply`, `onObserve`, `onBackOff`.
- [x] **S-64 Accessibility:** VoiceOver labels and full keyboard navigation. Menu cards read as one sentence ("Output: AirPods Pro", then the status, warning and battery); icon-only buttons are named; the current device in a list is "selected". Settings rows with small buttons are one element with named actions (move, remove, never use, allow, turn a rule on or off). Switches and pickers carry their row's title, decorative icons are hidden, Reduce Motion turns off the panel animation, and the shortcut's panel is announced. Checked through the accessibility tree and by hand with VoiceOver.
- [x] **S-66 SwiftUI review fixes** (2026-12-09). A review against Apple's SwiftUI guidance (the swiftui-specialist and swiftui-whats-new-27 skills from Xcode) found no outdated SwiftUI APIs and correct list identity throughout; these are its findings, one commit each:
  - [x] a. The menu panel stops redrawing on every app launch and quit. `AppState.ruleState` stores only what the rules look at (`RuleContext.relevant(to:)`, 3 tests), so the panel depends on it instead of on every running app.
  - [x] b. Rule rows look up each app's icon once, not on every redraw: `ConditionIcon` caches found icons by bundle ID. App-target code, so no unit test; checked that it builds.
  - [x] c. `NSApp.activate()` instead of the deprecated `activate(ignoringOtherApps:)` (`SettingsView`), as the rest of the app already does.
  - [x] d. `.menuStyle(.button)` with `.buttonStyle(.borderless)` instead of the soft-deprecated `.borderlessButton` (the Available rows' "More" menu in Settings → Devices).
  - [x] e. The welcome window respects Reduce Motion: steps change without animating, as the menu panel already does.
  - [x] f. Esc skips the welcome window (on its first step, where Skip is), like Cancel in the rule editor.
  - [x] g. The menu's role row, the Available and Ignored rows and the welcome steps become their own views.
  - [x] h. Key-path bindings instead of hand-written get/set bindings where they fit.
  - [x] i. Rows are given their data instead of looking it up in the whole model.
  - [x] j. Deleting a rule asks first ("Delete this rule?"), from the minus button, the context menu and VoiceOver's actions. A confirmation rather than undo: a menu bar app's Settings window has no Edit menu for ⌘Z.
  - Not done: localization (English only for now); `Tab` (needs macOS 15); `reorderable()` (needs macOS 27 and the CI Xcode lacks it).
- [x] **S-67 Check Now** next to the daily update switch in Settings → General, so checking right away doesn't mean finding the About tab.
- [ ] **S-65 Spotlight and Shortcuts actions** with App Intents ("Switch output to headphones"). **Parked on branch `s-65-app-intents`** (2026-12-09): Switch Output, Switch Input, Switch to Next Output, Pause and Resume, with App Shortcuts. No Xcode project needed: `bundle-app.sh` builds with the compiler's const values and runs `appintentsmetadataprocessor`, and Shortcuts lists the actions. But running one fails (`LinkDaemon.ProcessRegistry error 0`): macOS only runs App Intents for apps whose signature has a team ID, and releases are ad-hoc signed (S-70). Merge it if Steadio gets a Developer ID.

## M7 Release

- [x] **S-70 Distribution decision:** paid Developer ID with notarization, or free unsigned releases. Chose free: ad-hoc signed, not notarized, universal.
- [x] **S-71 DMG** and GitHub Releases. `scripts/make-dmg.sh` builds it and the README has install steps. v0.1.0 published 2026-12-07.
- [x] **S-72 Auto-updates** with Sparkle 2: a daily check of `appcast.xml` on GitHub, signed with an EdDSA key (`scripts/release.sh`). Settings → General can turn it off.
- [x] **S-73 README:** demo GIF, install steps, how it compares with Audio Lock, Glued and AirMate.
- [x] **S-74 Homebrew cask.** Homebrew's main cask list refuses apps that fail Gatekeeper since 2026-09-01, so the cask lives in this repo's own tap (`Casks/steadio.rb`); Homebrew 7 also needs `brew trust` for third-party taps.
- [x] **S-76 Website:** a landing page in `site/`, published to GitHub Pages (https://mohamedzeina.github.io/Steadio/) by `.github/workflows/site.yml`. `scripts/release.sh` updates its download link.
- [x] **S-77 Disk image layout:** a small window with Steadio on the left, an arrow, and Applications on the right, like most Mac apps' disk images.
- [x] **S-78 First-launch hint where people look:** macOS blocks the first launch until it's allowed in Privacy & Security, and most people click Download without reading the Install steps. A line under the site's Download button, and a second line in the disk image window: "First launch: allow it in System Settings → Privacy & Security" (ships with the next release).
- [~] **S-75 Launch:** r/macapps post and Show HN, plus a short write-up on taming CoreAudio from Swift. The write-up is out on dev.to (2026-12-09): https://dev.to/mohamedzeina/taming-coreaudio-from-swift-3m0c. Show HN waits: HN restricts Show HNs from new accounts, so it needs some account history first. Reddit skipped.
