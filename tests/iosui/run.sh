#!/bin/zsh -f
# Run only against the specified, already booted Simulator. Never choose a real device.
set -euo pipefail
umask 077
if (( $# < 2 )); then
  print -u2 'Usage: tests/iosui/run.sh SIMULATOR_UDID NEW_RESULT_PATH [--focus] [TestClass/testMethod ...]'
  exit 2
fi
device="$1"
output="${2:A}"
shift 2
cd "${0:A:h}"
if [[ ! "$device" =~ ^[[:xdigit:]-]{36}$ ]] ||
   ! xcrun simctl list devices booted | grep -F "($device) (Booted)" >/dev/null; then
  print -u2 'Provide the UDID of a booted iPhone simulator.'
  exit 2
fi
if [[ -e "$output" ]]; then
  print -u2 'Choose a new results directory.'
  exit 2
fi
extra=()
if [[ "${1:-}" == '--focus' ]]; then
  shift
  extra+=('SWIFT_ACTIVE_COMPILATION_CONDITIONS=CASTLE_FOCUS_UI')
fi
if (( $# == 0 )); then
  set -- CastleUI
fi
only=()
for test in "$@"; do
  if [[ "$test" == CastleUI || "$test" == CastleUI/testPhotosShare ]]; then
    # Both extensions appear as Castle AM. A test must never pick the other target.
    if xcrun simctl get_app_container "$device" com.jamesgui.castleam app >/dev/null 2>&1 &&
       xcrun simctl get_app_container "$device" com.jamesgui.castleam.focus app >/dev/null 2>&1; then
      print -u2 'Use a simulator with just one Castle edition to test the share sheet.'
      exit 2
    fi
  fi
  only+=("-only-testing:CastleUI/$test")
done
mkdir -p "$output"
result=0
xcodebuild test -project CastleUI.xcodeproj -scheme CastleUI \
  -derivedDataPath "$output/DerivedData" -resultBundlePath "$output/UI.xcresult" \
  -parallel-testing-enabled NO -destination "id=$device" ONLY_ACTIVE_ARCH=YES \
  "${extra[@]}" "${only[@]}" 2>&1 | tee "$output/UI.log" || result="$?"
if [[ -d "$output/UI.xcresult" ]]; then
  xcrun xcresulttool export attachments --path "$output/UI.xcresult" --output-path "$output/screens"
fi
exit "$result"
