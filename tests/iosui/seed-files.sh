#!/bin/zsh -f
# Stage only repository-owned fixtures in this disposable simulator's On My iPhone.
set -euo pipefail
umask 077
cd "${0:A:h}/../.."
device="${1:-}"
if [[ ! "$device" =~ ^[[:xdigit:]-]{36}$ ]] ||
   ! xcrun simctl list devices booted | grep -F "($device) (Booted)" >/dev/null; then
  print -u2 'Specify the UDID of a booted, disposable iPhone simulator.'
  exit 2
fi
# The first boot can finish before Files creates its local storage directory.
# Wait for the system to create it. Never guess a container or create it here.
folder=''
for attempt in {1..30}; do
  group=$(xcrun simctl get_app_container "$device" com.apple.DocumentsApp groups 2>/dev/null |
    awk -F '\t' '$1 == "group.com.apple.FileProvider.LocalStorage" { print $2 }') || group=''
  if [[ -n "$group" && -d "$group/File Provider Storage" ]]; then
    folder="$group/File Provider Storage"
    break
  fi
  if (( attempt == 1 )); then
    xcrun simctl launch "$device" com.apple.DocumentsApp >/dev/null 2>&1 || true
  fi
  if (( attempt < 30 )); then sleep 1; fi
done
if [[ -z "$folder" || "${folder:A}" != *"/$device/data/Containers/Shared/AppGroup/"* ]]; then
  print -u2 'Cannot find On My iPhone on the specified simulator after 30 attempts.'
  exit 2
fi
for name in CastleMovie.mp4 CastleStill.png CastleBroken.mp4 CastleUITestDaily; do
  if [[ -e "$folder/$name" || -L "$folder/$name" ]]; then
    print -u2 "Refusing to overwrite $name."
    exit 2
  fi
done
cp -n docs/assets/Pulse.mp4 "$folder/CastleMovie.mp4"
cp -n docs/assets/brief.png "$folder/CastleStill.png"
mkdir "$folder/CastleUITestDaily"
set -C
printf 'Not a valid MP4' >"$folder/CastleBroken.mp4"
