#!/bin/zsh -f
# Exercise the production delivery state machine with memory-only storage and no network.
set -eu
cd "${0:A:h}/../.."
build=$(mktemp -d "${TMPDIR:-/tmp}/castle-delivery.XXXXXXXX")
trap 'rm -rf -- "$build"' EXIT
cp server/replay.json server/exchange-closures.json "$build/"
cp ios/Reels/morning/episode.json "$build/episode.json"
# Use the same bundle lookup as an unpaired phone, without touching any app container.
mkdir -p "$build/Reels/morning"
cp ios/Reels/morning/{episode.json,film.mp4} "$build/Reels/morning/"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  -parse-as-library -D CASTLE_DELIVERY_TESTS ios/Shared/Inbox.swift \
  ios/App/Models.swift ios/App/MorningGate.swift ios/App/MorningVisit.swift \
  ios/App/Companion.swift ios/App/Library.swift \
  tests/delivery/DeliveryTests.swift -o "$build/check"
cd "$build"
./check
