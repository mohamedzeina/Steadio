#!/bin/sh
# Build the release disk image: build/Steadio-<version>.dmg, holding a
# universal Steadio.app and an Applications shortcut to drag it onto.
#
#   scripts/make-dmg.sh
#
# The window is laid out like most Mac apps' disk images (S-77): small,
# Steadio on the left, an arrow, Applications on the right. Finder saves
# that layout in the image's .DS_Store, so this script asks Finder to set
# it up (the first run asks to let Terminal control Finder).
#
# The app is ad-hoc signed, not notarized (S-70), so macOS blocks the
# first launch until it's allowed in Privacy & Security (see README).
set -eu
cd "$(dirname "$0")/.."

UNIVERSAL=1 scripts/bundle-app.sh release

version="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SteadioCore/Steadio.swift)"
volname="Steadio $version"
dmg="build/Steadio-$version.dmg"
rw=build/Steadio-rw.dmg
stage=build/dmg

if [ -d "/Volumes/$volname" ]; then
    echo "eject /Volumes/$volname first: Finder would lay out that disk instead" >&2
    exit 1
fi

rm -rf "$stage" "$dmg" "$rw"
mkdir -p "$stage/.background"
cp -R build/Steadio.app "$stage/"
ln -s /Applications "$stage/Applications"
cp Design/dmg-background.tiff "$stage/.background/background.tiff"

hdiutil create -quiet -volname "$volname" -srcfolder "$stage" \
    -fs HFS+ -format UDRW -size 40m "$rw"
rm -rf "$stage"

# Under /Volumes, where Finder can see it.
mount="$(hdiutil attach -readwrite -noverify -noautoopen "$rw" | sed -n 's#^/dev/[^	]*	[^	]*	##p' | tail -1)"
trap 'hdiutil detach -quiet "$mount" 2>/dev/null || true' EXIT

# The window is 560 x 340 pt inside, as the background; positions are the
# icons' centres, which the background's arrow sits between.
osascript <<EOF
tell application "Finder"
    tell disk "$volname"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        -- The bounds include the 28 pt title bar.
        set bounds of container window to {200, 120, 760, 488}
        set opts to the icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 128
        set text size of opts to 13
        set background picture of opts to file ".background:background.tiff"
        set position of item "Steadio.app" of container window to {150, 150}
        set position of item "Applications" of container window to {410, 150}
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF

# Finder writes .DS_Store lazily; wait for it before detaching.
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -f "$mount/.DS_Store" ] && break
    sleep 1
done
rm -rf "$mount/.fseventsd"
sync
hdiutil detach -quiet "$mount"
trap - EXIT

hdiutil convert -quiet "$rw" -format UDZO -imagekey zlib-level=9 -o "$dmg"
rm -f "$rw"

# The app is in the image now. A Steadio.app left in build/ shows up in
# Launchpad and the Apps view next to the installed one, so remove it.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u "$(pwd)/build/Steadio.app" 2>/dev/null || true
rm -rf build/Steadio.app

echo "built $dmg"
shasum -a 256 "$dmg"
