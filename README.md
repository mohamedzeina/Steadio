<p align="center"><img src="Design/logo-256.png" width="128" height="128" alt="Steadio icon: a sound wave settling into a steady line"></p>

# Steadio

A macOS menu bar app that keeps your audio devices where you want them.

macOS picks audio devices for you, and it often picks wrong: connect AirPods and your mic switches to their low-quality one, wake the Mac and the output jumps to a monitor's speakers, join a call and the headset you wanted isn't selected. Steadio lets you choose which devices to use and when, and keeps them that way.

## Planned features

- **Device priority:** rank outputs and inputs; Steadio uses the highest-ranked one that's connected.
- **Mic pinning:** keep the built-in or USB mic even when AirPods connect as the output.
- **Rules:** switch automatically based on context, e.g. "when Zoom is running, use the headset" or "when the desk display is connected, use the speakers".
- **Menu bar control:** see and change the current devices at a glance; quick switch from the keyboard.

## Status

Early planning. Built with Swift, SwiftUI (`MenuBarExtra`) and CoreAudio.
