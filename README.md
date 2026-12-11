<p align="center"><img src="Design/logo-256.png" width="128" height="128" alt="Steadio icon: a hi-fi knob set to a chosen position"></p>

# Steadio

A macOS menu bar app that keeps your audio devices where you want them.

**[mohamedzeina.github.io/Steadio](https://mohamedzeina.github.io/Steadio/)**

macOS picks audio devices for you, and it often picks wrong. Connect AirPods and your mic switches to their low-quality one, which also drops your music to call quality. Wake the Mac and the output jumps to a monitor's speakers. Join a call and the headset you wanted isn't selected. Steadio lets you choose which devices to use and when, and keeps them that way.

<p align="center"><img src="Design/launch.gif" width="720" alt="AirPods connect and macOS moves the mic to them; Steadio puts the Mac's mic back. Then: rank your devices once, rules for apps and displays, and your picks win."></p>

- [What it does](#what-it-does)
- [Install](#install)
- [Using Steadio](#using-steadio)
- [Command-line tool](#command-line-tool)
- [Privacy](#privacy)
- [How it compares](#how-it-compares)
- [Building from source](#building-from-source)
- [How it works](#how-it-works)
- [License](#license)

## What it does

**Keeps the devices you ranked.** Rank your outputs and inputs. Steadio uses the highest-ranked one that's connected. When a device connects or disconnects, when the Mac wakes, and at launch, it waits for macOS to finish its own switching and then puts things back.

**Keeps your mic when AirPods connect.** Put your Mac's mic first in the input ranking and AirPods become an output only. Their own mic would drop playback to call quality, and the menu warns you when that happens.

**Rules for context.** Switch on what's going on: "when Zoom is running, use the headset" or "when the desk display is connected, use its speakers". Rules come before the ranking, and the first matching rule wins.

**Respects your choices.** Pick a device by hand, from Steadio or from Control Center, and Steadio leaves it alone until it disconnects. "Use My Ranking" goes back to your order.

**Handles the awkward cases.**
- With the lid closed, the built-in mic can't hear you, so Steadio moves to the next mic you ranked.
- Devices you never want, like a monitor's speakers or a virtual device, can be set to "Never Use Automatically". If macOS picks one, Steadio moves off it.
- If something keeps switching a device back, Steadio stops fighting after more than three corrections in a minute, waits five minutes, and says so in the menu.

**Shows what's going on.** The menu shows each device and why it's in use ("Top of your ranking", "Rule · Zoom is running", "Your pick · until it disconnects"), plus AirPods battery for left, right and case. The Activity tab lists recent switches and who made them: Steadio, macOS or you.

**Stays out of the way.** Updates itself (checked once a day; Settings → General). Optional notifications when Steadio switches, a keyboard shortcut to cycle outputs (⌃⌥O or ⌃⌥⌘O), "Pause for 1 hour", and Open at Login. Steadio works with VoiceOver and the keyboard.

## Install

Requires macOS 14 or later, on Apple silicon or Intel.

1. Download `Steadio-<version>.dmg` from the [latest release](https://github.com/mohamedzeina/Steadio/releases/latest).
2. Open it and drag Steadio into Applications.
3. Open Steadio. macOS says it can't check it for malicious software. Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down to Security and click **Open Anyway** next to "Steadio was blocked". Confirm with your password.

On macOS 14, steps 3 and 4 are simpler: Control-click Steadio in Applications, choose **Open**, then **Open** again.

Open Steadio from Applications, not from the disk image: macOS remembers where Open at Login starts it from.

You only do steps 3 and 4 once. macOS asks because Steadio isn't notarized: that needs a paid Apple Developer account. The code is all here, and you can [build it yourself](#building-from-source) instead.

### With Homebrew

Steadio has its own tap, since Homebrew's main list only takes notarized apps:

```sh
brew tap mohamedzeina/steadio https://github.com/mohamedzeina/Steadio
brew trust mohamedzeina/steadio
brew install --cask steadio
```

The first launch still needs steps 3 and 4 above.

### Skipping the first-launch check

If you prefer Terminal, this does the same as steps 3 and 4:

```sh
xattr -dr com.apple.quarantine /Applications/Steadio.app
```

## Using Steadio

The first time Steadio opens, it asks two questions: which mic to keep, and where sound should play first. It suggests an answer for each, and either can be left to macOS.

After that, everything is in the menu bar:

- **The menu** shows your output and input, why each one is in use, and a list to switch by hand.
- **Settings → Devices** is where you rank devices. Drag them into order, add or remove them, and mark the ones never to use.
- **Settings → Rules** adds rules. A rule's condition is an app running or a display connected; it can set the output, the input or both.
- **Settings → General** has automatic switching, notifications, the shortcut, the menu bar icon and Open at Login.
- **Settings → Activity** shows recent switches. "Copy as Text" is useful for bug reports.

Steadio manages the output and input devices. It doesn't change the alerts device (system sounds).

## Command-line tool

The package also builds `steadio`, a small tool for inspecting and setting devices:

```
steadio list [--json]    Show connected audio devices; * marks the defaults
steadio defaults         Show the current output, input and alert devices
steadio set <role> <device>
                         Make a device the default. <role> is output, input
                         or alerts; <device> is a name, part of one, or a UID
steadio watch            Print devices connecting and defaults changing,
                         live, until Ctrl-C
```

For example, `steadio set input macbook` or `steadio watch` while you connect AirPods. Run it with `swift run steadio …` from the repository.

## Privacy

Steadio makes one kind of network connection: once a day it checks for a new version by fetching [`appcast.xml`](appcast.xml) from this repository on GitHub. Nothing about you or your devices is sent, and you can turn it off in Settings → General. There are no analytics and no crash reporting. Steadio reads audio device properties, never audio itself, and it doesn't use the microphone.

What it reads, and why:

| What | Why |
| --- | --- |
| Audio devices and the current defaults (CoreAudio) | The whole point |
| Running apps | Rules like "when Zoom is running" |
| Connected external displays | Rules like "when the desk display is connected" |
| Bluetooth battery levels (`system_profiler`) | Showing AirPods battery in the menu |
| Whether the lid is closed (IOKit) | Skipping the built-in mic when it can't hear you |
| `appcast.xml` on GitHub, once a day | Offering updates ([Sparkle](https://sparkle-project.org)) |

Settings are saved to `~/Library/Application Support/Steadio/settings.json`. The activity log is kept in memory and cleared when Steadio quits. Steadio needs no special permissions. The keyboard shortcut doesn't need Accessibility access, and notifications are off unless you turn them on.

## How it compares

- **[Audio Lock](https://apps.apple.com/us/app/audio-lock/id1460671099?mt=12)** saves an input and an output and switches back to them when they reconnect. Steadio ranks several devices for each role and adds rules, manual picks and the lid-closed fallback.
- **[Glued](https://github.com/wjm99/Glued)** keeps AirPods connected to the Mac while audio plays. It solves a different problem: which Mac the AirPods connect to, not which devices the Mac uses.
- **[AirMate](https://apps.apple.com/us/app/airmate/id1495082233?mt=12)** helps you get back to your preferred output after AirPods disconnect, and mutes the Mac when headphones are unplugged. Steadio switches automatically, covers the input too, and has rules.

Steadio doesn't route individual apps to different devices ("Spotify to the speakers, Zoom to the headset"). That needs a virtual audio driver, like the one SoundSource uses.

## Building from source

You need macOS 14 or later and Xcode. Its command-line tools are enough to build and test, and full Xcode compiles the layered app icon. Its one dependency, [Sparkle](https://sparkle-project.org) for updates, is fetched by SwiftPM.

```sh
git clone https://github.com/mohamedzeina/Steadio.git
cd Steadio
swift build                  # build everything
swift test                   # run the tests; no audio hardware needed
scripts/bundle-app.sh        # build build/Steadio.app (release)
open build/Steadio.app
```

`scripts/bundle-app.sh debug` builds a debug app instead. The app is signed ad hoc, which is enough to run it on the Mac that built it. `scripts/make-dmg.sh` builds the release disk image, `build/Steadio-<version>.dmg`, for Apple silicon and Intel. `scripts/release.sh` does that, signs the image for updates, and adds it to `appcast.xml` and the Homebrew cask.

To try Steadio without touching your own settings, point it at another file:

```sh
STEADIO_SETTINGS=/tmp/steadio-test.json build/Steadio.app/Contents/MacOS/Steadio
```

A fresh file shows the first-run setup again. Normally only one copy of Steadio runs at a time; a copy started this way can run alongside it.

## How it works

```
SteadioApp (SwiftUI menu bar app)     steadio (command-line tool)
            \                            /
             SteadioCore (Swift package)
             ├── PolicyEngine: devices + settings → which devices to use   (pure, tested)
             ├── AutoSwitcher: watches for changes, applies the plan
             └── AudioSystem protocol
                   ├── CoreAudioSystem: real CoreAudio
                   └── FakeAudioSystem: for tests
```

The policy engine never touches CoreAudio. It takes the connected devices, your ranking and rules, and what's in use, and returns which devices should be the defaults. That keeps the hard logic testable without real hardware. The tests run against the fake audio system.

`AutoSwitcher` watches CoreAudio for changes. It waits for macOS to finish switching, then works out who made the change (Steadio, macOS or you) from timing, and applies the plan. Devices are keyed by their CoreAudio UID, since numeric IDs change across reboots.

The plan and progress are in [BACKLOG.md](BACKLOG.md).

## License

MIT. See [LICENSE](LICENSE).
