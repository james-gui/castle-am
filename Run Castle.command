#!/bin/zsh -f
set -eu
cd -q -- "${0:A:h}"
umask 077

# Finder may start Terminal without the usual Homebrew, uv or fnm paths.
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.local/share/fnm/aliases/default/bin"
export PYTHONDONTWRITEBYTECODE=1
preview=0
edition=Castle
title='Castle AM'
for option in "$@"; do
    case "$option" in
        --preview) preview=1 ;;
        --focus) edition=Focus; title='Castle AM   ·   Focus' ;;
        *) print -u2 'Launch with --focus, --preview or both.'; exit 2 ;;
    esac
done
print "$title   ·   iPhone Simulator"

if ! xcrun --find simctl >/dev/null 2>&1; then
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
    xcrun --find simctl >/dev/null 2>&1 || {
        print -u2 'Open full Xcode, finish setup and install an iOS Simulator runtime. See ios/RUN.md.'
        exit 1
    }
fi

if (( preview )); then
    exec /usr/bin/python3 -E -S -B -u -m tools.run_simulator "$@"
fi

setup_error() {
    print -u2 -- "$1"
    print -u2 "See ios/RUN.md for setup, or open Preview $edition.command to watch the included films."
    exit 1
}

# Check the renderer before downloading any dependencies or narration models.
command -v uv >/dev/null || setup_error 'Install uv to prepare Python 3.12.'
node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 18 ? 0 : 1)' >/dev/null 2>&1 \
    || setup_error 'Install Node.js 18 or newer with npm for the film renderer.'
if [[ -z "${CHROMIUM:-}" ]]; then
    for apps in /Applications "$HOME/Applications"; do
        for browser in 'Google Chrome' Chromium; do
            candidate="$apps/$browser.app/Contents/MacOS/$browser"
            if [[ -f "$candidate" && -x "$candidate" ]]; then
                CHROMIUM="$candidate"
                break 2
            fi
        done
    done
fi
if [[ "${CHROMIUM:-}" != /* || ! -f "${CHROMIUM:-}" || ! -x "${CHROMIUM:-}" ]]; then
    setup_error 'Install Google Chrome or set CHROMIUM to the full path of a Chromium executable.'
fi
export CHROMIUM

if [[ ! -x server/render/node_modules/.bin/esbuild || ! -d server/render/node_modules/three ]]; then
    npm --version >/dev/null 2>&1 || setup_error 'Install npm with Node.js for the film renderer.'
    npm ci --prefix server/render --include=dev --no-audit --no-fund \
        || setup_error 'Couldn’t install the film renderer. Check your internet connection and try again.'
fi

if [[ ! -e .venv && ! -L .venv ]]; then
    uv venv --python 3.12 .venv || setup_error 'Couldn’t prepare Python 3.12 in .venv.'
fi
if [[ ! -x .venv/bin/python ]] || ! .venv/bin/python -c 'import sys; sys.exit(sys.version_info[:2] != (3, 12))'; then
    setup_error 'Castle needs Python 3.12. Move the existing .venv aside and launch again.'
fi
uv pip install --python .venv/bin/python -r server/requirements.txt \
    || setup_error 'Couldn’t prepare the Python renderer. Check the error above.'

exec .venv/bin/python -u -m tools.run_simulator "$@"
