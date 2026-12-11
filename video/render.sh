#!/bin/zsh
# Renders the launch video from LaunchVideo.swift: SwiftUI draws each frame
# (1920×1080, 30 fps), ffmpeg joins them. Writes to Design/:
#   launch.mp4         1280 wide, for the site
#   launch-poster.jpg  the frame the site shows before the video plays
#   launch.gif         960 wide, for the README and dev.to
# These ship silent. The 1080p versions stay in video/out/: launch.mp4 silent,
# launch-sound.mp4 with the soundtrack (for social posts), mixed by sound.py
# (recorded effects, sfx/) and mix.py (a bed of GarageBand's Apple Loops,
# read from /Library: GarageBand must be installed).
# Needs ffmpeg and rsvg-convert (Homebrew).
set -euo pipefail
cd "${0:A:h}"

mkdir -p out
rm -rf out/frames && mkdir out/frames
rsvg-convert -w 512 -h 512 ../Design/icon.svg -o out/icon.png
# swiftc treats only a file named main.swift as a script with top-level code.
cp LaunchVideo.swift out/main.swift
swiftc -O -swift-version 5 out/main.swift -o out/LaunchVideo
./out/LaunchVideo out/frames out/icon.png

ff=(ffmpeg -y -loglevel error)
$ff -framerate 30 -i out/frames/%04d.png -c:v libx264 -crf 18 -preset slow \
    -pix_fmt yuv420p -movflags +faststart out/launch.mp4
$ff -framerate 30 -i out/frames/%04d.png -vf scale=1280:-2 -c:v libx264 -crf 23 \
    -preset slow -pix_fmt yuv420p -movflags +faststart ../Design/launch.mp4
# Frame 160: "Steadio puts it back."
$ff -i out/frames/0160.png -vf scale=1280:-2 -q:v 3 ../Design/launch-poster.jpg
# One 256-colour palette for the whole film, error-diffusion dither (a pattern
# dither bands the soft gradients), and only the changed rectangle per frame.
gif="fps=12,scale=960:-1:flags=lanczos"
$ff -i out/launch.mp4 -vf "$gif,palettegen=max_colors=256:stats_mode=full" out/palette.png
$ff -i out/launch.mp4 -i out/palette.png \
    -lavfi "$gif[x];[x][1:v]paletteuse=dither=sierra2_4a:diff_mode=rectangle" ../Design/launch.gif

python3 -I sound.py out/sfx.wav
python3 -I mix.py out/sfx.wav out/sound.wav ${BED:-harmonic-waves}
$ff -i out/launch.mp4 -i out/sound.wav -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k \
    -shortest out/launch-sound.mp4

ls -lh out/launch.mp4 out/launch-sound.mp4 ../Design/launch.mp4 ../Design/launch-poster.jpg ../Design/launch.gif
