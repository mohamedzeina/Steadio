#!/bin/sh
# Render the logo SVGs into the files an app and the README need.
#
#   AppIcon.iconset/  every size macOS asks for (16 to 1024 px)
#   Steadio.icns      the same, packed for the app bundle
#   logo-256.png      for the README
#   glyph-*.png       the bare mark at menu bar sizes (18 pt, 1x and 2x)
#
# Needs rsvg-convert (brew install librsvg) and iconutil (ships with macOS).
set -eu
cd "$(dirname "$0")"

python3 make-logo.py

rm -rf AppIcon.iconset
mkdir AppIcon.iconset
for size in 16 32 128 256 512; do
    rsvg-convert -w "$size" -h "$size" icon.svg -o "AppIcon.iconset/icon_${size}x${size}.png"
    rsvg-convert -w $((size * 2)) -h $((size * 2)) icon.svg -o "AppIcon.iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns AppIcon.iconset -o Steadio.icns

rsvg-convert -w 256 -h 256 icon.svg -o logo-256.png
rsvg-convert -w 18 -h 18 glyph.svg -o glyph-18.png
rsvg-convert -w 36 -h 36 glyph.svg -o glyph-18@2x.png

echo "rendered AppIcon.iconset, Steadio.icns, logo-256.png and glyphs"
