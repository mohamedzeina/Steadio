#!/bin/zsh
# Download counts for each release, from GitHub's public API.
# The site, the Homebrew cask and Sparkle updates all fetch the DMG from
# GitHub Releases, so these numbers cover every way of getting Steadio.
set -euo pipefail

curl -fsS https://api.github.com/repos/mohamedzeina/Steadio/releases |
python3 -I -c '
import json, sys
total = 0
for release in json.load(sys.stdin):
    for asset in release["assets"]:
        count = asset["download_count"]
        total += count
        print("%-10s %-24s %6d" % (release["tag_name"], asset["name"], count))
print("%-35s %6d" % ("total", total))
'
