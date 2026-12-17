#!/bin/zsh -f
# Standalone phone importer, using only the public replay and a disposable home.
set -eu
umask 077
cd "${0:A:h}/../.."
build=$(mktemp -d "${TMPDIR:-/tmp}/castle-phone.XXXXXXXX")
trap 'rm -rf -- "$build"' EXIT
mkdir -p "$build/home" "$build/tmp" "$build/Reels/morning"
cp server/replay.json server/exchange-closures.json "$build/"
cp ios/Reels/morning/{episode.json,cover.jpg,film.mp4} "$build/Reels/morning/"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  -D CASTLE_PHONE -parse-as-library ios/Shared/Inbox.swift ios/App/Models.swift \
  ios/App/PhoneEdition.swift ios/App/PhoneFolder.swift ios/App/PhoneStyle.swift \
  ios/App/MorningGate.swift ios/App/MorningVisit.swift ios/App/Library.swift ios/App/Companion.swift \
  tests/phone/PhoneTests.swift -o "$build/check"
cd "$build"
HOME="$build/home" CFFIXED_USER_HOME="$build/home" TMPDIR="$build/tmp" ./check
