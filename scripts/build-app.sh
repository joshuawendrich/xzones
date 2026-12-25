#!/bin/zsh
# Builds XZones with SwiftPM and wraps the binary in a signed .app bundle at build/XZones.app.
#
#   scripts/build-app.sh             # release build
#   CONFIG=debug scripts/build-app.sh
#   SIGN_IDENTITY="Developer ID Application: …" scripts/build-app.sh
set -euo pipefail

cd "${0:A:h}/.."   # zsh: ${0:A:h} is the absolute directory of this script

CONFIG="${CONFIG:-release}"
APP="build/XZones.app"

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/XZones" "$APP/Contents/MacOS/XZones"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Required by the MIT license of the code derived from PowerToys; shown in About XZones.
cp THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/THIRD_PARTY_NOTICES.md"

# macOS remembers the Accessibility grant per code signature. With a real certificate the grant
# survives rebuilds. An ad-hoc signature ("-") changes with every build, so you'd have to
# re-enable XZones in System Settings after each one.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  echo "warning: no Apple Development certificate found, signing ad-hoc." >&2
  echo "         Accessibility permission will reset on every rebuild." >&2
  SIGN_IDENTITY="-"
fi

# --options runtime enables the Hardened Runtime, which notarization requires if the app is shared later.
codesign --force --options runtime --timestamp=none --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"

echo "Built $APP (signed with: $SIGN_IDENTITY)"
