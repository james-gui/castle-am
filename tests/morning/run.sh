#!/bin/zsh -f
# The executable runs in a private temporary directory with deterministic fixture clocks.
set -eu
cd "${0:A:h}/../.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/castle-morning.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
flags=(-swift-version 5 -strict-concurrency=complete -warnings-as-errors)
xcrun --sdk iphonesimulator swiftc "${flags[@]}" -target "$(uname -m)-apple-ios17.0-simulator" -typecheck ios/App/MorningGate.swift
xcrun swiftc "${flags[@]}" -target "$(uname -m)-apple-macosx14.0" -parse-as-library \
  ios/App/MorningGate.swift tests/morning/MorningGateTests.swift -o "$scratch/check"
"$scratch/check"
