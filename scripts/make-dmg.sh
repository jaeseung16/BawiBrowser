#!/bin/zsh
#
# make-dmg.sh — package an exported BawiBrowser.app into a drag-to-Applications DMG,
# then sign, notarize and staple the DMG.
#
# Usage:
#   scripts/make-dmg.sh [--skip-notarize] [--profile NAME] [--out DIR] /path/to/BawiBrowser.app
#
#   --skip-notarize   Build and sign the DMG only (no upload to Apple).
#   --profile NAME    notarytool Keychain profile (default: $NOTARY_PROFILE or "BawiBrowser-notary").
#   --out DIR         Where to write the DMG (default: <repo>/dist, which is git-ignored).
#
# Input: the app exported from Xcode Organizer → Distribute App → Direct Distribution.
# One-time setup for notarization: see "Distributing a DMG" in README.md.

set -euo pipefail

SCRIPT_PATH="${0:A}"
SCRIPT_DIR="${SCRIPT_PATH:h}"
REPO_DIR="${SCRIPT_DIR:h}"

NOTARIZE=1
PROFILE="${NOTARY_PROFILE:-BawiBrowser-notary}"
OUT_DIR="$REPO_DIR/dist"
APP=""

usage() { sed -n '3,14p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

while (( $# )); do
  case "$1" in
    --skip-notarize) NOTARIZE=0 ;;
    --profile) PROFILE="${2:?--profile needs a name}"; shift ;;
    --out) OUT_DIR="${2:?--out needs a directory}"; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option: $1" >&2; usage 1 ;;
    *) APP="$1" ;;
  esac
  shift
done

[[ -n "$APP" ]] || { echo "error: give the path to the exported BawiBrowser.app" >&2; usage 1; }
[[ -d "$APP" && "$APP" == *.app ]] || { echo "error: not an .app bundle: $APP" >&2; exit 1; }
APP="${APP:A}"

step() { print -P "\n%B==> $1%b"; }

# 1. Check the app is signed with Developer ID and read its version and team.
step "Checking $APP"
codesign --verify --deep --strict "$APP"
SIGN_INFO="$(codesign -dvv "$APP" 2>&1)"
TEAM_ID="$(sed -n 's/^TeamIdentifier=//p' <<<"$SIGN_INFO")"
grep -q '^Authority=Developer ID Application' <<<"$SIGN_INFO" || {
  echo "error: the app is not signed with a Developer ID Application certificate." >&2
  echo "       Export it with Distribute App → Direct Distribution." >&2
  exit 1
}
VERSION="$(defaults read "$APP/Contents/Info" CFBundleShortVersionString)"
NAME="${APP:t:r}"
echo "App $NAME $VERSION, team $TEAM_ID"
if spctl --assess --type execute "$APP" 2>/dev/null; then
  echo "App is notarized."
else
  echo "warning: the app itself is not notarized; notarizing the DMG will cover it." >&2
fi

# 2. Stage the app next to an Applications link and build a compressed DMG.
DMG="$OUT_DIR/$NAME-$VERSION.dmg"
mkdir -p "$OUT_DIR"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

step "Building $DMG"
ditto "$APP" "$STAGE/${APP:t}"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
if diskutil image create from -h >/dev/null 2>&1; then
  # macOS 27+: hdiutil create is deprecated in favor of diskutil image.
  diskutil image create from --format UDZO --volumeName "$NAME $VERSION" "$STAGE" "$DMG" >/dev/null
else
  hdiutil create -volname "$NAME $VERSION" -srcfolder "$STAGE" -format UDZO -ov "$DMG" >/dev/null
fi

# 3. Sign the DMG with the same team's Developer ID Application certificate.
step "Signing the DMG"
IDENTITY="$(security find-identity -v -p codesigning \
  | grep "Developer ID Application" | grep "($TEAM_ID)" | head -1 | awk '{print $2}')"
[[ -n "$IDENTITY" ]] || { echo "error: no Developer ID Application identity for team $TEAM_ID in the Keychain" >&2; exit 1; }
codesign --sign "$IDENTITY" --timestamp "$DMG"
codesign --verify "$DMG"

# 4. Notarize and staple.
if (( NOTARIZE )); then
  step "Notarizing with Keychain profile \"$PROFILE\" (usually takes a few minutes)"
  RESULT="$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait | tee /dev/stderr)"
  if ! grep -q 'status: Accepted' <<<"$RESULT"; then
    SUB_ID="$(sed -n 's/^ *id: //p' <<<"$RESULT" | head -1)"
    echo "error: notarization was not accepted. See why with:" >&2
    echo "  xcrun notarytool log $SUB_ID --keychain-profile \"$PROFILE\"" >&2
    exit 1
  fi
  step "Stapling"
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature -vv "$DMG"
else
  echo "\nSkipped notarization (--skip-notarize)."
fi

step "Done: $DMG"
