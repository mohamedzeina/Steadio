# Steadio: notes for Claude Code

Steadio is a macOS menu bar app that keeps audio devices where the user wants them: device priority, mic pinning when AirPods connect, and context rules. See `README.md` for the product and `BACKLOG.md` for the plan. **`BACKLOG.md` is the source of truth for what's done and what's next.**

## Where we left off (2026-12-09, end of session: Steadio paused, waiting for feedback)

- **Milestones:** M0 to M6 are done, S-66 included. M7 release: everything is done except S-75 launch. S-25 (AirPlay) was dropped: not needed.
- **Released:** v0.1.0 (S-71, tag at `8df1175`), v0.2.0, the first with Sparkle updates (S-72), then 0.2.1, 0.2.2 and 0.2.3 below. The latest is 0.2.3. The 0.2.0 DMG on GitHub matches the local build (sha256 `ae30956e…`), and `appcast.xml` and the cask point at it. v0.1.0 users have to update by hand once. Mohamed exported the Sparkle private key to back it up.
- **Live:** the website (S-76) at https://mohamedzeina.github.io/Steadio/, and the Homebrew tap (S-74).
- **v0.2.3 (2026-12-09), the latest:** the disk image's first-launch hint (S-78) and the shared device list (`DeviceMenuModel.choices`). The DMG on GitHub matches the local build (sha256 `f466dce5…`); the appcast, cask and site point at it. The site's line under Download (S-78) went live before it.
- **v0.2.2 (2026-12-09):** Check Now in Settings → General (S-67) and the laid-out disk image window (S-77). The DMG on GitHub matches the local build (sha256 `9e32767c…`); the appcast, cask and site point at it.
- **v0.2.1 (2026-12-09):** the switch log (category `switches`, see Facts learned) and S-66, the SwiftUI review fixes (checked by hand before release). The DMG on GitHub matches the local build (sha256 `1763fa79…`); `appcast.xml`, the cask and the site point at it. Mohamed checked the Sparkle update by hand: a 0.2.0 copy in /Applications offered 0.2.1 and installed it cleanly. That copy in /Applications is now his real install. Also on `main`: `scripts/downloads.sh` (download counts per release) and the site's live download badge.
- **Google Meet check (2026-12-08):** Mohamed saw Meet pick other devices than Steadio's once; on a retest Meet used the system defaults. The likely cause was Meet or Chrome remembering a specific device ("Same as System" avoids it). No Steadio bug found.
- **Sibling project:** Stowaway (`../Stowaway`, https://github.com/mohamedzeina/Stowaway), a background-items inspector, started 2026-12-08 from Project-Researcher's checked idea list. It follows Steadio's layout and process.
- **Open for the next session:**
  - S-75 launch: the CoreAudio article is on dev.to (https://dev.to/mohamedzeina/taming-coreaudio-from-swift-3m0c, labelled AI-written). Show HN waits until Mohamed's new HN account has history (HN restricts Show HNs from new accounts); Mohamed doesn't want to post on Reddit. Drafts in `docs/launch/` (Show HN, `devto.md` and its cover). They're local only, kept out of git by `.git/info/exclude`. Mohamed posts them himself; tick S-75 after.
  - Watch for feedback: dev.to comments, GitHub issues, `scripts/downloads.sh`. Real bugs come first.
  - Domain: maybe later (`steadioapp.com` looked free). Adding one means a DNS record plus `site/CNAME`; GitHub redirects github.io links to it.
- **Release process:** Mohamed uploads releases by hand on GitHub (no `gh` here). Bump the version in `Sources/SteadioCore/Steadio.swift` (the scripts read it from there), run `scripts/release.sh` (DMG, Sparkle signature, `appcast.xml` item, cask version and checksum, the site's download link), upload the DMG to a GitHub release, and only then push `appcast.xml`, the cask and `site/index.html`.
- **Done and checked by hand:** S-13 (AirPods log), S-33 (ranking), S-43 (lid closed), M5 rules (an app rule with AirPods), S-63 activity log (seen with real switches), S-22 Open at Login, S-64 VoiceOver, S-60 notifications, S-61 shortcut, S-62 first-run setup.
- **S-65 parked:** the Shortcuts actions are done on branch `s-65-app-intents` but can't run in ad-hoc-signed builds (see Facts learned). Merge it only if Mohamed buys the Apple Developer Program, which would also remove the first-launch warning.
- **Skipped:** S-54 Wi-Fi condition (needs Location Services; the display condition covers most cases).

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
  - `SwitchNotice.swift`: the wording of a switch notification (S-60).
  - `RoleStatus.swift`: the menu's "what and why" line per role.
  - `DeviceSymbol.swift`: `symbolNames(forOutput:)`, the SF Symbols for the menu bar icon.
  - `Settings.swift`: `Settings` (including `ignored`, S-35, and `setUpDone`, which decodes as true when missing so existing users skip setup), `SettingsStore` (JSON in Application Support, or the path in `STEADIO_SETTINGS` for test copies) and priority-editing helpers.
  - `Onboarding.swift`: first-run suggestions (`suggestedMic`, `suggestedOutput`) and `apply` (S-62).
  - `CoreAudio/`: the real implementation (`CoreAudioSystem`), typed property wrappers, and the property listeners behind `events()`.
- `Sources/steadio`: the command-line tool (`main.swift`).
- `Sources/SteadioApp`: the SwiftUI menu bar app (`AppState.swift` owns the shared models, settings, the switcher and which Settings tab/role to show; `MenuPanel.swift` is the menu bar panel (`.menuBarExtraStyle(.window)`); `DeviceViews.swift` shared device tiles; `SteadioApp.swift` scenes and the menu bar icon, `SettingsView.swift`, `RulesView.swift` (Rules tab and editor sheet), `ActivityView.swift` (Activity tab), `RuleContextMonitor.swift` (running apps and external displays), `Notifier.swift` (S-60), `HotKey.swift` and `SwitchHUD.swift` (S-61), `WelcomeView.swift` (first-run setup window, S-62), `LoginItem.swift`, `Updater.swift` (Sparkle, S-72)). Only one Steadio.app runs at a time: a second copy quits in `applicationWillFinishLaunching`, unless `STEADIO_SETTINGS` is set. A menu bar app isn't active, so opening Settings must raise the window itself (see `SettingsButton`). `scripts/bundle-app.sh` builds `build/Steadio.app` (Info.plist in `scripts/`, icon from `Design/`; `UNIVERSAL=1` for both architectures). `scripts/make-dmg.sh` builds the release DMG: universal, ad-hoc signed, not notarized (S-70 chose free releases). Its window layout (S-77: Steadio, an arrow, Applications, with `Design/dmg-background.tiff`) is set by asking Finder over AppleScript on a read-write copy mounted under /Volumes (Finder can't see other mount points); eject any mounted disk of the same name first. `site/index.html` is the landing page (S-76), one self-contained file with the app icon inlined as an animated SVG; `.github/workflows/site.yml` publishes it with `Design/logo-256.png`, `Design/demo.png` (still the link preview and the dev.to image) and the launch video to GitHub Pages. `video/` makes the launch video: `LaunchVideo.swift` draws every frame in SwiftUI (a camera over a rebuilt macOS desktop, cuts on the music's downbeats), `render.sh` writes `Design/launch.mp4` (site, silent), `launch-poster.jpg` and `launch.gif` (README), plus `video/out/launch-sound.mp4` for social posts: `sound.py` places the recorded CC0 effects in `video/sfx/` (sources in its LICENSE.md) and `mix.py` adds a music bed built from GarageBand's Apple Loops, read from /Library and never committed (`BED=` picks the loop set). Never synthesise sound in code: it sounds like a game.
- `Tests/SteadioCoreTests`: Swift Testing tests, run with `swift test`. Shared devices in `Fixtures.swift`.
- `Design/`: icon sources and renders. Edit `make-logo.py` (geometry and colours in one place), then run `render-icons.sh`. `Steadio.icon` is the layered Icon Composer document.

## Facts learned

- Sparkle (S-72) comes from SwiftPM; `bundle-app.sh` copies `Sparkle.framework` into `Contents/Frameworks` and adds the `@executable_path/../Frameworks` rpath. Its tools are in `.build/artifacts/sparkle/Sparkle/bin/`. The EdDSA private key is in the login Keychain under account `steadio`; losing it means existing copies can't verify new updates. The feed is `appcast.xml` on `main`, read through raw.githubusercontent.com.

- On macOS 26 a Bluetooth headset is **two devices**, `<address>:output` and `<address>:input`, sharing one name. Mic pinning only has to manage the `:input` one.
- An iPhone appears as an input device through Continuity (transport `continuityCamera`).
- CoreAudio fires several listener callbacks per change; `events()` deduplicates by comparing with the last value.
- SwiftPM writes the deployment target (14.0) as the binary's SDK version, and macOS gives apps "built" against an SDK older than 26 the old pre-Liquid Glass look. `bundle-app.sh` stamps the real SDK in with `vtool -set-build-version`. Check with `vtool -show-build`.
- System Events can't open a window-style `MenuBarExtra` (click and AXPress do nothing); a real `CGEvent` click on the status item does. Find it with `get {position, size} of menu bar item 1 of menu bar 2`.
- AirPods battery: `system_profiler SPBluetoothDataType -json` gives `device_batteryLevelLeft/Right/Case` (and `Main` for other headphones) under `device_connected`. Values are localized: "%98" on this Mac, "98%" elsewhere.
- Icon Composer files: colours are written `extended-srgb:r,g,b,a` (see Xcode's template `icon.json`). `ictool` (inside Icon Composer.app) renders any appearance from the command line; `actool` compiles `.icon` into `Assets.car` but exits 0 on errors and needs absolute paths.
- Mohamed's icon style is Dark (`AppleIconAppearanceTheme = RegularDark`), so `NSWorkspace` icons on this Mac render the dark variant: black background. Use `ictool --rendition Default` to see the default look.
- To read what VoiceOver sees, walk the app's `AXUIElement` tree (`AXUIElementCreateApplication`, `kAXChildrenAttribute`, `AXUIElementCopyActionNames`); it works for the open menu bar panel too.
- An `NSHostingView` as a borderless panel's content view, with SwiftUI pushing min/max sizes onto the window, can loop on layout until AppKit throws `NSGenericException` (the S-61 panel crashed this way). `SwitchHUD` keeps the hosting view in a plain container with `sizingOptions = [.intrinsicContentSize]` and sizes the panel itself.
- Switches go to the unified log too (category `switches`): `/usr/bin/log show --last 1h --predicate 'subsystem == "io.github.mohamedzeina.steadio" && category == "switches"' --info`, or `log stream` with the same predicate to watch live.
- In zsh, `log` is a shell builtin; use `/usr/bin/log show --predicate 'subsystem == "io.github.mohamedzeina.steadio"' --info`. The app logs notification permission there.
- A menu-bar-only (`.accessory`) app's Settings window stays inactive (grey traffic lights). `SettingsView` switches to `.regular` while it's open and back on close.
- When AirPods connect, macOS moves output, input **and alerts** to them in the same second (seen with `steadio watch`, S-13), and moves all three back on disconnect. That's the core problem Steadio solves.
- GitHub's release download for Sparkle's zip sometimes fails with a 500 (seen on `d11d5f6`); CI's "Fetch dependencies" step retries it.
- CI runs an older Xcode than this Mac (Xcode 26.6, Swift 6.3.3 in December 2026), and that compiler can crash where the local one doesn't. Passing a main-actor method straight into a SwiftUI `Binding(set:)` crashed it; wrap it in a closure (`{ setEnabled($0) }`).
- App Intents without Xcode: build with `-Xswiftc -emit-const-values -Xswiftc -const-gather-protocols-list -Xswiftc <json>` (the protocol list Xcode generates, saved on the S-65 branch as `scripts/app-intents-protocols.json`), then run `xcrun appintentsmetadataprocessor` on the `.swiftconstvalues` files into `Contents/Resources/Metadata.appintents`. Shortcuts then lists the actions. But `linkd` only runs them for apps whose signature has a team ID ("Unable to get teamId", then `LinkDaemon.ProcessRegistry error 0` and a run that hangs), so ad-hoc-signed apps can't use App Intents. Two copies with one bundle ID confuse its indexing: `lsregister -u` the other one to test.
- A `build/Steadio.app` left on disk shows up in the Apps view and Launchpad next to /Applications/Steadio.app, so Steadio looks installed twice: building registers it with LaunchServices. `make-dmg.sh` deletes it after packing the DMG; after a hand check with a test build, delete it (`lsregister -u` it, then `rm -rf build/Steadio.app`). `build/` is also a symlink to `build.noindex/` (made by `bundle-app.sh`) so Spotlight skips it.
- dev.to shrinks every animated image to 560 px wide and re-encodes it as a lossy WebP, however good the GIF. The article uses a sharp still (`video/out/devto-still.png`, the fix frame, rendered by `render.sh`'s frames) linked to the site. For motion there, embed a video (`{% youtube … %}` or `{% vimeo … %}`).
- GitHub Pages: re-running a failed Site run can fail with "Multiple artifacts named github-pages". Start a fresh run instead (Actions → Site → Run workflow).
- Switcher tests must not wait with fixed sleeps: CI runners are slow and busy. Use `waitForSettle(switcher, system)` (every delivered event handled and no longer settling) or `waitUntil { … }` from `Fixtures.swift`.
