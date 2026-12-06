#!/bin/sh
# Build the release disk image: build/Steadio-<version>.dmg, holding a
# universal Steadio.app and an Applications shortcut to drag it onto.
#
#   scripts/make-dmg.sh
#
# The app is ad-hoc signed, not notarized (S-70), so macOS blocks the
# first launch until it's allowed in Privacy & Security (see README).
set -eu
cd "$(dirname "$0")/.."

UNIVERSAL=1 scripts/bundle-app.sh release

version="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SteadioCore/Steadio.swift)"
dmg="build/Steadio-$version.dmg"
stage=build/dmg

rm -rf "$stage" "$dmg"
mkdir -p "$stage"
cp -R build/Steadio.app "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "Steadio $version" -srcfolder "$stage" \
    -fs HFS+ -format UDZO "$dmg"
rm -rf "$stage"

echo "built $dmg"
shasum -a 256 "$dmg"
