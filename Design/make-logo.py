#!/usr/bin/env python3
"""Generate Steadio's logo as SVG.

The mark is a sound wave that settles: big swings on the left calm down
into a flat, steady line, ending in a dot that anchors it. That's what
Steadio does to your audio devices.

Writes, next to this script:
  icon.svg   the app icon (1024 x 1024, macOS icon grid)
  glyph.svg  the bare mark in black, for the menu bar and README

Run render-icons.sh afterwards to make the PNGs and Steadio.icns.
"""
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent


def wave_path(x0, x1, flat_from, cy, amplitude, cycles, samples=240):
    """A sine that decays to nothing at `flat_from`, then runs flat to x1."""
    points = []
    span = flat_from - x0
    for i in range(samples + 1):
        t = i / samples
        # Ease the amplitude to zero so the wave lands smoothly on the line.
        envelope = (1 - t) ** 1.25
        y = cy - amplitude * envelope * math.sin(2 * math.pi * cycles * t)
        points.append((x0 + span * t, y))
    points.append((x1, cy))
    head, *rest = points
    return f"M{head[0]:.1f} {head[1]:.1f} " + " ".join(f"L{x:.1f} {y:.1f}" for x, y in rest)


def mark(color, x0, x1, cy, scale):
    """The wave plus its anchor dot, as SVG elements."""
    stroke = 46 * scale
    dot_r = 40 * scale
    dot_x = x1
    line_end = dot_x - dot_r - stroke * 1.1
    path = wave_path(x0, line_end, x0 + (line_end - x0) * 0.74, cy, 105 * scale, 1.5)
    return (
        f'<path d="{path}" fill="none" stroke="{color}" stroke-width="{stroke:.1f}" '
        f'stroke-linecap="round" stroke-linejoin="round"/>\n'
        f'  <circle cx="{dot_x:.1f}" cy="{cy:.1f}" r="{dot_r:.1f}" fill="{color}"/>'
    )


# macOS icon grid: an 824 pt rounded square centred on a 1024 canvas,
# leaving room for the system shadow.
icon = f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.35" y2="1">
      <stop offset="0" stop-color="#6366F1"/>
      <stop offset="0.55" stop-color="#4338CA"/>
      <stop offset="1" stop-color="#1E1B4B"/>
    </linearGradient>
    <linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.22"/>
      <stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="ink" gradientUnits="userSpaceOnUse" x1="232" y1="0" x2="770" y2="0">
      <stop offset="0" stop-color="#A5F3FC"/>
      <stop offset="0.55" stop-color="#FFFFFF"/>
    </linearGradient>
  </defs>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)"/>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#sheen)"/>
  {mark("url(#ink)", 232, 770, 512, 1.0)}
</svg>
"""

# The glyph has no background; it's drawn tight in a square so it reads
# at menu bar size (rendered as a template image, black + alpha).
glyph = f"""<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  {mark("#000000", 40, 466, 256, 0.82)}
</svg>
"""

(HERE / "icon.svg").write_text(icon)
(HERE / "glyph.svg").write_text(glyph)
print("wrote icon.svg and glyph.svg")
