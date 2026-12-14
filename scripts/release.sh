#!/bin/bash
# Build a Keycord release that opens on any Mac: dist/Keycord-<version>.dmg, notarized by Apple.
#
#   scripts/release.sh 1.0.0                  the real thing (needs the one-time setup below)
#   scripts/release.sh 1.0.0 --skip-notarize  a test run: same steps, no upload to Apple
#
# Steps: translation check and tests -> universal app signed with Developer ID, hardened runtime
# and a secure timestamp -> DMG (app + Applications shortcut), signed -> notarized by Apple and
# the ticket stapled -> checked the way Gatekeeper checks a download -> SHA-256 and a Homebrew
# cask with the new version and checksum.
#
# One-time setup (see README, "Releasing"):
#   1. Apple Developer Program membership; in Xcode > Settings > Accounts > Manage Certificates,
#      add a "Developer ID Application" certificate.
#   2. xcrun notarytool store-credentials keycord --apple-id <you> --team-id <TEAM>
#      (it asks for an app-specific password from account.apple.com; stored in the keychain).
# Optional: SIGN_IDENTITY picks a certificate, NOTARY_PROFILE a keychain profile other than
# "keycord", GITHUB_REPO (owner/name) overrides the repository taken from the "origin" remote.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: scripts/release.sh <major.minor.patch> [--skip-notarize]" >&2
  exit 2
fi
NOTARIZE=1
[ "${2:-}" = "--skip-notarize" ] && NOTARIZE=0
PROFILE="${NOTARY_PROFILE:-keycord}"
# owner/name for the cask's download URL: GITHUB_REPO, else the GitHub remote "origin".
ORIGIN="$(git remote get-url origin 2>/dev/null || true)"
[[ "$ORIGIN" == *github.com* ]] && ORIGIN_REPO="$(sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##' <<< "$ORIGIN")" || ORIGIN_REPO=""
REPO="${GITHUB_REPO:-${ORIGIN_REPO:-OWNER/keycord}}"
DIST="dist"
DMG="$DIST/Keycord-$VERSION.dmg"

say() { printf '\n\033[1m%s\033[0m\n' "$*" >&2; }
fail() { printf '\n\033[31mrelease failed: %s\033[0m\n' "$*" >&2; exit 1; }

# --- Identity and credentials, checked before anything slow ------------------------------
# A keychain used only for signing (README, "Releasing"): unlocked with a password kept in the
# login keychain, and codesign may use its key without asking, so a release never stops for a
# dialog. Identities are picked by SHA-1, because two certificates can share the same name.
SIGNING_KC="$HOME/Library/Keychains/keycord-signing.keychain-db"
if [ -f "$SIGNING_KC" ]; then
  KCPASS="$(security find-generic-password -s "Keycord signing keychain" -w 2>/dev/null || true)"
  [ -n "$KCPASS" ] && security unlock-keychain -p "$KCPASS" "$SIGNING_KC"
  unset KCPASS
fi
devid_hash() { security find-identity -v -p codesigning ${1:+"$1"} 2>/dev/null | awk '/"Developer ID Application/ {print $2; exit}'; }
IDENTITY="${SIGN_IDENTITY:-}"
[ -z "$IDENTITY" ] && [ -f "$SIGNING_KC" ] && IDENTITY="$(devid_hash "$SIGNING_KC")"
[ -z "$IDENTITY" ] && IDENTITY="$(devid_hash)"
if [ -z "$IDENTITY" ]; then
  if [ "$NOTARIZE" = 1 ]; then
    fail "no \"Developer ID Application\" certificate in the keychain. Add one in Xcode > Settings > Accounts > Manage Certificates (needs the Apple Developer Program), or test with --skip-notarize."
  fi
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')"
  [ -n "$IDENTITY" ] || fail "no signing certificate at all; open Xcode once and sign in with your Apple ID."
  say "TEST BUILD: signed with a development certificate. Other Macs will refuse to open it."
fi
if [ "$NOTARIZE" = 1 ]; then
  xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 \
    || fail "no working notarization credentials named \"$PROFILE\". Run: xcrun notarytool store-credentials $PROFILE --apple-id <your Apple ID> --team-id <your team ID>  (or --key AuthKey_<ID>.p8 --key-id <ID> --issuer <issuer ID> for an App Store Connect API key)"
fi

# --- Checks ----------------------------------------------------------------------------------
say "Checking translations and running tests…"
python3 scripts/l10n.py check | tail -1
TESTS="$(swift test 2>&1)" || { echo "$TESTS" | tail -30 >&2; fail "tests failed"; }
echo "$TESTS" | grep -E "Executed [0-9]+ tests" | tail -1

# --- Build and sign ----------------------------------------------------------------------------
say "Building Keycord $VERSION (Apple silicon + Intel)…"
# Keep the source in step, so day-to-day builds show the version too.
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" Resources/Info.plist
# Its own folder: replacing build/Keycord.app would give the copy you run a signature that
# Input Monitoring was not granted to, and it would silently stop counting.
APP="$(OUT=build/release/Keycord.app UNIVERSAL=1 SIGN_IDENTITY="$IDENTITY" TIMESTAMP=1 VERSION="$VERSION" scripts/bundle.sh)"

codesign --verify --deep --strict "$APP" || fail "the app's signature does not verify"
ARCHS="$(lipo -archs "$APP/Contents/MacOS/Keycord")"
[[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] || fail "expected a universal binary, got: $ARCHS"
# Read codesign's output whole: `codesign … | grep -q` breaks under pipefail when grep stops early.
ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)"
[[ "$ENTITLEMENTS" != *get-task-allow* ]] || fail "the app carries the debugging entitlement (get-task-allow); Apple rejects that"
SIGNATURE="$(codesign -dv --verbose=4 "$APP" 2>&1)"
[[ "$SIGNATURE" == *"(runtime)"* ]] || fail "hardened runtime is off"
[[ "$SIGNATURE" == *"Timestamp="* ]] || fail "the signature has no secure timestamp"

# --- Disk image --------------------------------------------------------------------------------
say "Making $DMG…"
mkdir -p "$DIST"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "Keycord $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

# --- Notarize ----------------------------------------------------------------------------------
if [ "$NOTARIZE" = 1 ]; then
  say "Sending to Apple for notarization (usually a few minutes)…"
  RESULT="$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format json)"
  STATUS="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("status",""))' <<< "$RESULT")"
  ID="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))' <<< "$RESULT")"
  if [ "$STATUS" != "Accepted" ]; then
    xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2 || true
    fail "Apple did not accept the build (status: ${STATUS:-unknown}); its log is above"
  fi
  xcrun stapler staple -q "$DMG"
  xcrun stapler validate -q "$DMG"
fi

# --- Check it the way a downloaded copy is checked ---------------------------------------------
say "Checking the disk image…"
MNT="$(mktemp -d)"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MNT" "$DMG"
codesign --verify --deep --strict "$MNT/Keycord.app" || { hdiutil detach -quiet "$MNT"; fail "the app in the image does not verify"; }
GK="$(spctl --assess --type execute -vv "$MNT/Keycord.app" 2>&1 || true)"
hdiutil detach -quiet "$MNT"
echo "$GK" | sed 's/^/  /' >&2
if [ "$NOTARIZE" = 1 ]; then
  [[ "$GK" == *"source=Notarized Developer ID"* ]] || fail "Gatekeeper does not accept the app as notarized"
fi

# --- Checksum and Homebrew cask ------------------------------------------------------------------
SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
echo "$SHA  $(basename "$DMG")" > "$DMG.sha256"
# The template's leading comment is for this repository; the published cask starts at `cask`.
sed -e '/^#/d' -e "s/@VERSION@/$VERSION/" -e "s/@SHA256@/$SHA/" -e "s#@REPO@#$REPO#g" packaging/homebrew/keycord.rb > "$DIST/keycord.rb"

say "Done."
echo "  $DMG  ($(du -h "$DMG" | cut -f1 | tr -d ' '), sha256 $SHA)" >&2
if [[ "$REPO" == OWNER/* ]]; then CASK_NOTE="; set GITHUB_REPO=owner/name to fill in the URL"; else CASK_NOTE=" for $REPO"; fi
echo "  $DIST/keycord.rb  (Homebrew cask$CASK_NOTE)" >&2
if [ "$NOTARIZE" = 1 ]; then
  echo "  Next: attach the DMG to a GitHub release tagged v$VERSION, then update the cask." >&2
else
  echo "  This was a test run: not notarized, for this Mac only." >&2
fi
echo "$DMG"
