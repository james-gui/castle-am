#!/bin/zsh
cd "${0:A:h}" || exit
export PYTHONDONTWRITEBYTECODE=1
printf 'Castle AM can share the sample demo with your iPhone on this Wi-Fi network.\nOnly use a trusted private network. The demo uses HTTP and fictional holdings.\n'
printf 'Press Return for a QR code, or Control-C to cancel.\n'
read -r ok
exec python3 tools/phone.py --host wifi --anytime
