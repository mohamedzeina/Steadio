#!/bin/sh
# Build Steadio.app from the SteadioApp target.
#
#   scripts/bundle-app.sh            release build into build/Steadio.app
#   scripts/bundle-app.sh debug      debug build
#
# The app is ad-hoc signed, enough to run on this Mac. Developer ID
# signing and notarization come with the release work (S-70, S-71).
set -eu
cd "$(dirname "$0")/.."

config="${1:-release}"
swift build -c "$config" --product SteadioApp
bin="$(swift build -c "$config" --show-bin-path)"

version="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SteadioCore/Steadio.swift)"
app=build/Steadio.app

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/SteadioApp" "$app/Contents/MacOS/Steadio"
cp Design/Steadio.icns "$app/Contents/Resources/Steadio.icns"
sed "s/__VERSION__/$version/g" scripts/Info.plist > "$app/Contents/Info.plist"
codesign --force --sign - "$app"

echo "built $app ($version, $config)"
