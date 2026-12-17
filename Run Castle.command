#!/bin/zsh -f
set -eu
cd -q -- "${0:A:h}"
umask 077

# Finder may start Terminal without the usual Homebrew, uv or fnm paths.
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.local/share/fnm/aliases/default/bin"
export PYTHONDONTWRITEBYTECODE=1
print 'Castle AM   ·   iPhone Simulator'

if ! xcrun --find simctl >/dev/null 2>&1; then
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
    xcrun --find simctl >/dev/null 2>&1 || {
        print -u2 'Open full Xcode, finish setup and install an iOS Simulator runtime. See ios/RUN.md.'
        exit 1
    }
fi

if ! command -v uv >/dev/null; then
    print -u2 'Install uv to prepare Python 3.12. See ios/RUN.md.'
    exit 1
fi
if [[ ! -e .venv && ! -L .venv ]]; then
    uv venv --python 3.12 .venv
fi
if [[ ! -x .venv/bin/python ]] || ! .venv/bin/python -c 'import sys; sys.exit(sys.version_info[:2] != (3, 12))'; then
    print -u2 'Castle needs Python 3.12. Move the existing .venv aside and launch again.'
    exit 1
fi
uv pip install --python .venv/bin/python -r server/requirements.txt

if [[ ! -x server/render/node_modules/.bin/esbuild || ! -d server/render/node_modules/three ]]; then
    command -v npm >/dev/null || {
        print -u2 'Install Node.js with npm for the film renderer. See ios/RUN.md.'
        exit 1
    }
    npm ci --prefix server/render --include=dev --no-audit --no-fund
fi

exec .venv/bin/python -u -m tools.run_simulator
