#!/bin/zsh -f
set -eu
cd -q -- "${0:A:h}"
umask 077
exec /usr/bin/python3 -E -S -B -u -m tools.export_phone_brief "$@"
