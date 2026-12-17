#!/bin/zsh -f
# Run on a booted iOS 17+ simulator. No installation, UI, credentials or network.
set -eu
umask 077
cd "${0:A:h}/../.."
device=${1:-${CASTLE_DEVICE_ID:-}}
if [[ -z "$device" ]]; then
  print -u2 "Usage: tests/playback/run.sh <booted simulator UDID>"
  exit 2
fi
scratch=$(mktemp -d "${TMPDIR:-/tmp}/castle-playback.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
bundle="$scratch/PlaybackTests.app"
mkdir -p "$bundle/Reels/morning"
cp ios/Reels/morning/{episode.json,film.mp4} "$bundle/Reels/morning/"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>PlaybackTests</string>
  <key>CFBundleIdentifier</key><string>org.example.castle.playbacktests</string>
  <key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
# Compile the production controller verbatim, without launching its SwiftUI views.
awk '
  /^import / { print }
  /^@MainActor final class Projection:/ { inside=1 }
  inside { print }
  inside && /^}$/ { inside=0; found=1; exit }
  END { if (!found) exit 1 }
' ios/App/Player.swift > "$scratch/Projection.swift"
xcrun --sdk iphonesimulator swiftc -swift-version 5 -parse-as-library \
  -target "$(uname -m)-apple-ios17.0-simulator" \
  ios/Shared/Inbox.swift ios/App/Models.swift "$scratch/Projection.swift" \
  tests/playback/PlaybackTests.swift -o "$bundle/PlaybackTests"
xcrun simctl spawn "$device" "$bundle/PlaybackTests"
