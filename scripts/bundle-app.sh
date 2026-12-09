#!/bin/sh
# Build Steadio.app from the SteadioApp target.
#
#   scripts/bundle-app.sh            release build into build/Steadio.app
#   scripts/bundle-app.sh debug      debug build
#
# UNIVERSAL=1 builds for both Apple silicon and Intel (for releases).
#
# The app is ad-hoc signed. Releases stay that way: no Developer ID or
# notarization (S-70), so people allow it once in Privacy & Security.
set -eu
cd "$(dirname "$0")/.."

config="${1:-release}"
arch=""
if [ "${UNIVERSAL:-}" = 1 ]; then arch="--arch arm64 --arch x86_64"; fi
# The const values let appintentsmetadataprocessor find the Shortcuts
# actions (S-65); Xcode passes the same flags, with this protocol list.
protocols="$(pwd)/scripts/app-intents-protocols.json"
# $arch is unquoted on purpose: it's zero or four words.
swift build -c "$config" $arch --product SteadioApp \
    -Xswiftc -emit-const-values -Xswiftc -const-gather-protocols-list -Xswiftc "$protocols"
bin="$(swift build -c "$config" $arch --show-bin-path)"

version="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SteadioCore/Steadio.swift)"
app=build/Steadio.app

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/SteadioApp" "$app/Contents/MacOS/Steadio"
# SwiftPM records the deployment target (14.0) as the SDK version too.
# macOS gives apps built against an SDK older than 26 the old,
# pre-Liquid Glass look, so stamp in the SDK we really built with.
sdk="$(xcrun --show-sdk-version)"
vtool -set-build-version macos 14.0 "$sdk" -replace -output "$app/Contents/MacOS/Steadio" "$app/Contents/MacOS/Steadio"
# Sparkle (S-72) ships inside the app. SwiftPM links it through @rpath
# and points that at its build folder, which holds this Mac's paths: swap
# that for the app's own Frameworks folder.
exe="$app/Contents/MacOS/Steadio"
mkdir -p "$app/Contents/Frameworks"
ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
otool -l "$exe" | awk '/cmd LC_RPATH/ { getline; getline; sub(/^ *path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print }' \
    | grep '/PackageFrameworks$' | while IFS= read -r path; do
        install_name_tool -delete_rpath "$path" "$exe"
    done
install_name_tool -add_rpath @executable_path/../Frameworks "$exe"
cp Design/Steadio.icns "$app/Contents/Resources/Steadio.icns"
cp Design/MenuBarGlyph.png Design/MenuBarGlyph@2x.png "$app/Contents/Resources/"
# The layered icon (macOS 26 and later draw it with Liquid Glass). actool
# also writes a Steadio.icns, replacing the flat one copied above. It
# resolves relative paths oddly and exits 0 on errors, hence absolute
# paths and the check for Assets.car. Without it, the flat icon stays.
root="$(pwd)"
xcrun actool "$root/Design/Steadio.icon" --compile "$root/$app/Contents/Resources" \
    --platform macosx --minimum-deployment-target 14.0 --app-icon Steadio \
    --output-partial-info-plist "$root/build/icon-partial.plist" >build/actool.log 2>&1 || true
if [ ! -f "$app/Contents/Resources/Assets.car" ]; then
    echo "note: couldn't compile Design/Steadio.icon (see build/actool.log); using the flat icon"
fi
sed "s/__VERSION__/$version/g" scripts/Info.plist > "$app/Contents/Info.plist"
# Shortcuts and Spotlight actions (S-65). Xcode extracts their metadata
# into Metadata.appintents; SwiftPM doesn't, so do it here from the
# compiler's const values. The metadata is the same for both
# architectures, so one set of values is enough.
intents_tmp="$(mktemp -d)"
find "$(dirname "$(dirname "$bin")")/Intermediates.noindex" -name '*.swiftconstvalues' \
    -path "*/$(basename "$bin")/SteadioApp-p.build/Objects-normal/arm64/*" > "$intents_tmp/const.txt"
ls "$root"/Sources/SteadioApp/*.swift > "$intents_tmp/sources.txt"
if [ -s "$intents_tmp/const.txt" ] && xcrun appintentsmetadataprocessor \
        --output "$root/$app/Contents/Resources" \
        --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
        --module-name SteadioApp \
        --sdk-root "$(xcrun --sdk macosx --show-sdk-path)" \
        --xcode-version "$(xcodebuild -version | sed -n 's/^Build version //p')" \
        --platform-family macOS --deployment-target 14.0 --target-triple arm64-apple-macos14.0 \
        --source-file-list "$intents_tmp/sources.txt" \
        --swift-const-vals-list "$intents_tmp/const.txt" >build/appintents.log 2>&1 \
    && [ -d "$app/Contents/Resources/Metadata.appintents" ]; then
    :
else
    echo "note: no App Intents metadata (see build/appintents.log); Shortcuts won't list Steadio's actions"
fi
rm -rf "$intents_tmp"
# Ad hoc, inside out: Sparkle's helpers and framework, then the app.
codesign --force --deep --sign - "$app/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - "$app"

echo "built $app ($version, $config)"
