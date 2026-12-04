#!/bin/bash
# One-step launcher: check tools, run tests, build Keycord.app, open it in the menu bar.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift not found. Install Xcode or the Command Line Tools: xcode-select --install"
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 not found (it compiles the translations). It comes with the Command Line Tools: xcode-select --install"
  exit 1
fi
[ -f .env.example ] && [ ! -f .env ] && cp .env.example .env

echo "Checking translations…"
if command -v node >/dev/null 2>&1; then
  python3 scripts/l10n.py check | tail -1 || true
else
  echo "(Node.js not found: skipping the translation check; the app still builds.)"
fi

echo "Running tests…"
swift test --quiet 2>&1 | tail -3

echo "Building Keycord.app…"
APP="$(./scripts/bundle.sh)"

pkill -x Keycord 2>/dev/null || true
open "$APP"
echo "Keycord is running in the menu bar (look for the keyboard icon)."
echo "Quit it from its ⋯ menu. App: $PWD/$APP"
