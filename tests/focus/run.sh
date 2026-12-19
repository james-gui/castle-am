#!/bin/zsh -f
# No account, app group, installed app or actual Screen Time store is touched.
set -eu
cd "${0:A:h}/../.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/castle-focus.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
types=(ios/App/MorningGate.swift ios/Focus/FocusLedger.swift)
flags=(-swift-version 5 -strict-concurrency=complete -warnings-as-errors)
xcrun --sdk iphonesimulator swiftc "${flags[@]}" -target "$(uname -m)-apple-ios26.5-simulator" \
  -typecheck "${types[@]}"
xcrun swiftc "${flags[@]}" -target "$(uname -m)-apple-macosx14.0" -parse-as-library \
  "${types[@]}" tests/focus/FocusTests.swift -o "$scratch/check"
TMPDIR="$scratch/" "$scratch/check"
