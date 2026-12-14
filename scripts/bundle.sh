#!/bin/bash
# Build Keycord.app (release) and print its path: build/Keycord.app, or OUT if set.
#
# Day to day (start.sh): this Mac's architecture, signed with an Apple Development identity if
# one exists, so the Input Monitoring permission survives rebuilds; otherwise signed ad hoc.
# For a release (scripts/release.sh sets these):
#   UNIVERSAL=1        one binary for Apple silicon and Intel
#   SIGN_IDENTITY=...  the certificate to sign with (a "Developer ID Application" one to ship)
#   TIMESTAMP=1        a secure timestamp in the signature, which notarization requires
#   VERSION=1.2.3      written to CFBundleShortVersionString, with a matching CFBundleVersion
#   PSEUDO=1           also add the en-XA pseudo-locale (localization sweeps only)
#   OUT=path/X.app     where to put the app. Input Monitoring is granted to one signature, so
#                      a build signed differently must not replace the copy you run day to day.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${UNIVERSAL:-0}" = "1" ]; then
  ARCHS=(--arch arm64 --arch x86_64)
else
  ARCHS=()
fi
swift build -c release --product Keycord ${ARCHS[@]+"${ARCHS[@]}"} >&2
BIN="$(swift build -c release ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)/Keycord"
APP="${OUT:-build/Keycord.app}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Keycord"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/" || true

if [ -n "${VERSION:-}" ]; then
  # 1.2.3 -> build 10203: always grows with the version, so updaters can compare it.
  IFS=. read -r MAJ MIN PAT <<< "$VERSION"
  BUILD=$(( ${MAJ:-0} * 10000 + ${MIN:-0} * 100 + ${PAT:-0} ))
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
fi

# Translations: Localization/<code>.json -> <code>.lproj. PSEUDO=1 adds the en-XA pseudo-locale
# used to find strings that were never localized (run: Keycord -AppleLanguages '(en-XA)').
EXTRA=""
if [ "${PSEUDO:-0}" = "1" ]; then python3 scripts/l10n.py pseudo >&2; EXTRA="en-XA"; fi
LANGS="$(python3 scripts/l10n.py build "$APP/Contents/Resources" $EXTRA)"
/usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations array" "$APP/Contents/Info.plist" >/dev/null
for l in $LANGS; do /usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations: string $l" "$APP/Contents/Info.plist" >/dev/null; done

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')}"
if [ -n "$IDENTITY" ]; then
  # Hardened runtime always; a secure timestamp only when asked (it needs Apple's server).
  FLAGS=(--force --options runtime --sign "$IDENTITY")
  [ "${TIMESTAMP:-0}" = "1" ] && FLAGS+=(--timestamp)
  codesign "${FLAGS[@]}" "$APP" >&2
else
  codesign --force --sign - "$APP" >&2
fi
echo "$APP"
