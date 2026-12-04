#!/usr/bin/env python3
"""Generate Steadio's icon.

The mark is a hi-fi knob set to a chosen position, its amber arc lit up to
that point: you pick where your audio goes, and it stays set there.

Writes, next to this script:
  icon.svg      the flat app icon (1024 x 1024, masked, with baked depth).
                Used for Steadio.icns (macOS 14 and 15) and the README.
  Steadio.icon/ the layered Icon Composer document for macOS 26 and later.
                Square, unmasked layers with no baked shadows or glows, so
                the system can add Liquid Glass (Apple HIG, App icons).
  glyph.svg     the bare mark in black, for template images.

Run render-icons.sh afterwards to make the PNGs, Steadio.icns and Assets.car.
"""
import json
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent

# Geometry, on Apple's 1024 px canvas.
CX, CY = 512, 512
TRACK_RADIUS = 322
TRACK_WIDTH = 44
SWEEP_START, SWEEP_END = 225, -45  # a knob's 270-degree travel
SETTING = 58                       # where the dial is set
KNOB_RADIUS = 238
FACE_RADIUS = 212
POINTER = (118, 186)               # inner and outer radius of the pointer
POINTER_WIDTH = 40

# Colours.
BACKGROUND = ("#30344A", "#0B0C16")
AMBER, ORANGE = "#FFC233", "#FF7A1A"
RIM = ("#6A6F84", "#181A23")
FACE = ("#4A4E61", "#22242F")


def polar(radius, degrees):
    a = math.radians(degrees)
    return CX + radius * math.cos(a), CY - radius * math.sin(a)


def arc(radius, start, end):
    """Clockwise arc from `start` to `end` degrees (0 = 3 o'clock)."""
    x0, y0 = polar(radius, start)
    x1, y1 = polar(radius, end)
    large = 1 if abs(start - end) > 180 else 0
    return f"M{x0:.1f} {y0:.1f} A{radius} {radius} 0 {large} 1 {x1:.1f} {y1:.1f}"


def squircle(half=412, n=5.0, steps=720):
    """macOS's continuous-corner icon shape, as a superellipse."""
    points = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        x = CX + half * math.copysign(abs(c) ** (2 / n), c)
        y = CY + half * math.copysign(abs(s) ** (2 / n), s)
        points.append(f"{x:.2f} {y:.2f}")
    return "M" + " L".join(points) + " Z"


def svg(body, defs="", size=1024):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 1024 1024">\n'
        f"<defs>{defs}</defs>\n{body}\n</svg>\n"
    )


def linear(id, colors, x1=0, y1=0, x2=0, y2=1, units=""):
    stops = "".join(f'<stop offset="{i / (len(colors) - 1):g}" stop-color="{c}"/>' for i, c in enumerate(colors))
    return f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"{units}>{stops}</linearGradient>'


LEVEL_GRADIENT = linear("level", [ORANGE, AMBER], 200, 800, 800, 250, ' gradientUnits="userSpaceOnUse"')
px, py = polar(POINTER[0], SETTING)
qx, qy = polar(POINTER[1], SETTING)
ex, ey = polar(TRACK_RADIUS, SETTING)

# Each piece once, so the flat icon and the layers can't drift apart.
track = (f'<path d="{arc(TRACK_RADIUS, SWEEP_START, SWEEP_END)}" fill="none" stroke="#FFFFFF" '
         f'stroke-opacity="0.12" stroke-width="{TRACK_WIDTH}" stroke-linecap="round"/>')
level = (f'<path d="{arc(TRACK_RADIUS, SWEEP_START, SETTING)}" fill="none" stroke="url(#level)" '
         f'stroke-width="{TRACK_WIDTH}" stroke-linecap="round"/>')
level_end = f'<circle cx="{ex:.1f}" cy="{ey:.1f}" r="14" fill="#FFFFFF" fill-opacity="0.9"/>'
knob = (f'<circle cx="{CX}" cy="{CY}" r="{KNOB_RADIUS}" fill="url(#rim)"/>'
        f'<circle cx="{CX}" cy="{CY}" r="{FACE_RADIUS}" fill="url(#face)"/>')
grooves = "".join(
    f'<circle cx="{CX}" cy="{CY}" r="{r}" fill="none" stroke="#FFFFFF" '
    f'stroke-opacity="{0.05 if i % 2 else 0.09}" stroke-width="2"/>'
    for i, r in enumerate(range(30, 196, 9))
)
pointer = (f'<line x1="{px:.1f}" y1="{py:.1f}" x2="{qx:.1f}" y2="{qy:.1f}" stroke="{AMBER}" '
           f'stroke-width="{POINTER_WIDTH}" stroke-linecap="round"/>')
KNOB_GRADIENTS = linear("rim", RIM) + linear("face", FACE, 0.2, 0, 0.8, 1)

# The flat icon bakes in what the system would otherwise add: a sheen, the
# knob's shadow, the glow of the level and the knob's lit top edge.
flat_defs = (
    linear("bg", BACKGROUND, 0, 0, 0.3, 1) + LEVEL_GRADIENT + KNOB_GRADIENTS
    + '<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.16"/>'
      '<stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>'
    + '<linearGradient id="edge" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.55"/>'
      '<stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>'
    + '<filter id="shadow" x="-30%" y="-30%" width="160%" height="170%"><feGaussianBlur in="SourceAlpha" stdDeviation="26"/>'
      '<feOffset dy="26"/><feComponentTransfer><feFuncA type="linear" slope="0.5"/></feComponentTransfer>'
      '<feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>'
    + '<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>'
    + f'<clipPath id="shape"><path d="{squircle()}"/></clipPath>'
)
glow = level.replace('stroke-linecap="round"/>', 'stroke-linecap="round" stroke-opacity="0.55" filter="url(#glow)"/>')
flat = svg(
    '<g clip-path="url(#shape)">'
    '<rect width="1024" height="1024" fill="url(#bg)"/><rect width="1024" height="1024" fill="url(#sheen)"/>'
    f"{track}{glow}{level}{level_end}"
    f'<g filter="url(#shadow)"><circle cx="{CX}" cy="{CY}" r="{KNOB_RADIUS}" fill="url(#rim)"/></g>'
    f'<circle cx="{CX}" cy="{CY}" r="{FACE_RADIUS}" fill="url(#face)"/>'
    f'<circle cx="{CX}" cy="{CY}" r="{KNOB_RADIUS - 2}" fill="none" stroke="url(#edge)" stroke-width="5"/>'
    f"{grooves}{pointer}</g>",
    flat_defs,
)
(HERE / "icon.svg").write_text(flat)

# Layered icon. Icon Composer stacks groups front to back as listed; the
# background is the document's fill, not a layer.
layers = {
    "pointer.svg": svg(pointer),
    "knob.svg": svg(knob + grooves, KNOB_GRADIENTS),
    "level.svg": svg(level + level_end, LEVEL_GRADIENT),
    "track.svg": svg(track),
}
bundle = HERE / "Steadio.icon"
(bundle / "Assets").mkdir(parents=True, exist_ok=True)
for name, content in layers.items():
    (bundle / "Assets" / name).write_text(content)


def p3(hex_color):
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"


def group(name, image, **settings):
    return {"layers": [{"image-name": image, "name": name}], **settings}


document = {
    "fill": {"linear-gradient": [p3(BACKGROUND[0]), p3(BACKGROUND[1])], "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 1}}},
    "groups": [
        group("pointer", "pointer.svg", shadow={"kind": "neutral", "opacity": 0.4}),
        group("knob", "knob.svg", shadow={"kind": "neutral", "opacity": 0.6},
              translucency={"enabled": True, "value": 0.2}),
        group("level", "level.svg", shadow={"kind": "layer-color", "opacity": 0.5}),
        group("track", "track.svg", translucency={"enabled": True, "value": 0.5}),
    ],
    "supported-platforms": {"squares": ["macOS"]},
}
(bundle / "icon.json").write_text(json.dumps(document, indent=2) + "\n")

# Glyph, for the menu bar. Template images use only transparency, so
# the pointer is cut out of the knob rather than drawn in white, and
# the view box is cropped to the mark so it fills the menu bar height.
GLYPH_STROKE = TRACK_WIDTH * 1.7
top = CY - TRACK_RADIUS - GLYPH_STROKE / 2
bottom = polar(TRACK_RADIUS, SWEEP_START)[1] + GLYPH_STROKE / 2
left = CX - TRACK_RADIUS - GLYPH_STROKE / 2
GLYPH_BOX = (left, top, 2 * (CX - left), bottom - top)
glyph = (
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{GLYPH_BOX[2]:.0f}" height="{GLYPH_BOX[3]:.0f}" '
    f'viewBox="{GLYPH_BOX[0]:.1f} {GLYPH_BOX[1]:.1f} {GLYPH_BOX[2]:.1f} {GLYPH_BOX[3]:.1f}">\n'
    f'<defs><mask id="cut"><rect x="0" y="0" width="1024" height="1024" fill="#FFFFFF"/>'
    f'<line x1="{px:.1f}" y1="{py:.1f}" x2="{qx:.1f}" y2="{qy:.1f}" stroke="#000000" '
    f'stroke-width="{POINTER_WIDTH * 1.5}" stroke-linecap="round"/></mask></defs>\n'
    f'<path d="{arc(TRACK_RADIUS, SWEEP_START, SWEEP_END)}" fill="none" stroke="#000000" stroke-opacity="0.35" '
    f'stroke-width="{GLYPH_STROKE}" stroke-linecap="round"/>\n'
    f'<path d="{arc(TRACK_RADIUS, SWEEP_START, SETTING)}" fill="none" stroke="#000000" '
    f'stroke-width="{GLYPH_STROKE}" stroke-linecap="round"/>\n'
    f'<circle cx="{CX}" cy="{CY}" r="{FACE_RADIUS + 10}" fill="#000000" mask="url(#cut)"/>\n'
    "</svg>\n"
)
(HERE / "glyph.svg").write_text(glyph)

print("wrote icon.svg, glyph.svg and Steadio.icon")
