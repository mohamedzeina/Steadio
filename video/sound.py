"""Mixes the launch video's soundtrack from recorded sound effects (sfx/,
CC0, sources in sfx/LICENSE.md), each placed on a frame of LaunchVideo.swift.
An optional music bed (not in the repository: see README) goes underneath.

Usage: python3 sound.py <out.wav> [music file]
"""

import array
import subprocess
import sys
import wave
from pathlib import Path

RATE = 48000
FPS = 30
LENGTH = 18.0  # seconds: LaunchVideo.swift's frameCount / fps
HERE = Path(__file__).parent

mix = array.array("f", [0.0]) * (int(RATE * LENGTH) * 2)  # stereo, interleaved


def load(path):
    """A sound as interleaved stereo floats at RATE, decoded by ffmpeg."""
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"],
        check=True, capture_output=True).stdout
    return array.array("f", raw)


def peak_index(samples):
    """The frame index (not sample) of the loudest point."""
    best, at = 0.0, 0
    for i in range(0, len(samples), 2):
        v = abs(samples[i]) + abs(samples[i + 1])
        if v > best:
            best, at = v, i // 2
    return at


def add(name, frame, db, peak=False, offset=0.0):
    """Places sfx/<name>.wav at a frame. With peak, its loudest point lands on it."""
    s = load(HERE / "sfx" / f"{name}.wav")
    start = int((frame / FPS + offset) * RATE) - (peak_index(s) if peak else 0)
    gain = 10 ** (db / 20)
    for i, v in enumerate(s):
        j = start * 2 + i
        if 0 <= j < len(mix):
            mix[j] += v * gain


def music(path, db):
    """The bed: fades in, dips before Steadio fixes the mic, fades out."""
    s = load(path)
    n = min(len(s), len(mix)) // 2
    fade_in, fade_out = 0.6 * RATE, 2.0 * RATE
    dip0, dip1 = int(at_seconds(126) * RATE), int(at_seconds(140) * RATE)
    gain = 10 ** (db / 20)
    for k in range(n):
        g = min(1.0, k / fade_in, (n - k) / fade_out)
        if dip0 <= k < dip1:  # pull the music down into the fix, then back
            mid = (dip0 + dip1) / 2
            g *= 0.45 + 0.55 * abs(k - mid) / (mid - dip0)
        mix[2 * k] += s[2 * k] * gain * g
        mix[2 * k + 1] += s[2 * k + 1] * gain * g


def at_seconds(frame):
    return frame / FPS


# Families: soft clicks/ticks, whooshes, one reward chime, one impact.
# Frames match the beats in LaunchVideo.swift.

# AirPods connect (the banner); Steadio's panel opens; the output moves.
add("pop-1", 3, -9)
add("open-1", 26, -11, peak=True)
add("tick-1", 34, -15)
# macOS takes the mic: the warning shows.
add("error", 54, -12)
# The fix: the reward chime over the one impact (the palette impact).
add("impact-1", 134, -3)
add("confirm-1", 134, -5)

# Pull back into Settings; the window lands, the ranking rows land.
add("whoosh-1", 229, -9, peak=True)
add("drop-1", 228, -13)
for k in range(3):
    add(f"tick-{k % 2 + 1}", 232 + 3 * k, -16 - k)
# The Rules tab; the rule switches on.
add("click-soft-1", 294, -10)
add("toggle-on", 318, -8)
# A pick by hand: the click.
add("click-soft-2", 386, -7)

# Endcard: a soft hit as the icon lands; the call to action.
add("impact-soft-1", 454, -6)
add("pop-2", 474, -15)

if len(sys.argv) > 2:
    music(sys.argv[2], -20)

# Fade the last half second; scale so the peak sits at -1 dBFS.
tail = int(0.5 * RATE)
total = len(mix) // 2
for k in range(total - tail, total):
    f = (total - k) / tail
    mix[2 * k] *= f
    mix[2 * k + 1] *= f
peak = max(abs(v) for v in mix) or 1.0
scale = 10 ** (-1 / 20) / peak * 32767

out = array.array("h", (int(v * scale) for v in mix))
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(out.tobytes())
