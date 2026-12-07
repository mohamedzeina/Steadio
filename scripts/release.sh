#!/bin/sh
# Prepare a release (S-72): build the disk image, sign it for Sparkle,
# add it to appcast.xml and point the Homebrew cask at it.
#
#   scripts/release.sh
#
# Bump the version in Sources/SteadioCore/Steadio.swift first. Signing
# uses the EdDSA private key saved in the login Keychain under the
# account "steadio" (generate_keys --account steadio); its public half is
# SUPublicEDKey in scripts/Info.plist.
#
# Nothing is published here. Afterwards, upload the DMG to a GitHub
# release, then commit and push appcast.xml and the cask: the appcast
# must not point at a download that doesn't exist yet.
set -eu
cd "$(dirname "$0")/.."

version="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SteadioCore/Steadio.swift)"
dmg="build/Steadio-$version.dmg"
url="https://github.com/mohamedzeina/Steadio/releases/download/v$version/Steadio-$version.dmg"

if grep -q "<sparkle:version>$version</sparkle:version>" appcast.xml; then
    echo "appcast.xml already has $version; bump the version first" >&2
    exit 1
fi

swift build -c release >/dev/null   # makes sure Sparkle's tools are downloaded
sign_update=.build/artifacts/sparkle/Sparkle/bin/sign_update

scripts/make-dmg.sh

# sign_update prints: sparkle:edSignature="…" length="…"
signature="$("$sign_update" --account steadio "$dmg")"
sha256="$(shasum -a 256 "$dmg" | cut -d ' ' -f 1)"
date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

# Newest first, right after the marker.
item="$(mktemp)"
cat > "$item" <<EOF
        <item>
            <title>Steadio $version</title>
            <pubDate>$date</pubDate>
            <sparkle:version>$version</sparkle:version>
            <sparkle:shortVersionString>$version</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
            <sparkle:fullReleaseNotesLink>https://github.com/mohamedzeina/Steadio/releases/tag/v$version</sparkle:fullReleaseNotesLink>
            <enclosure url="$url" type="application/octet-stream" $signature />
        </item>
EOF
awk -v item="$item" '
    { print }
    /<!-- releases -->/ { while ((getline line < item) > 0) print line }
' appcast.xml > appcast.xml.new
mv appcast.xml.new appcast.xml
rm -f "$item"

sed -i '' \
    -e "s/^  version \".*\"/  version \"$version\"/" \
    -e "s/^  sha256 \".*\"/  sha256 \"$sha256\"/" \
    Casks/steadio.rb

cat <<EOF

Steadio $version is ready:
  $dmg
  sha256 $sha256

Next:
  1. On GitHub, draft release v$version and upload $dmg.
  2. Publish it, then commit and push appcast.xml and Casks/steadio.rb.
EOF
