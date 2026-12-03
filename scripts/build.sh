#!/bin/bash
# Compile Vigie, signe l'app et son extension, et (option --install) l'installe dans /Applications.
#
#   ./scripts/build.sh               compile + signe (ad-hoc)
#   ./scripts/build.sh --install     … puis copie dans /Applications et lance l'app
#
# Variable facultative :
#   VIGIE_SIGN_IDENTITY="Apple Development: toi@exemple.com (XXXXXXXXXX)"
#   (certificat d'un Apple ID gratuit ; par défaut « - » = signature ad-hoc)
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
IDENTITY="${VIGIE_SIGN_IDENTITY:--}"
CONFIG="${VIGIE_CONFIGURATION:-Debug}"
BUILD_DIR="$ROOT/build"

say() { printf '\n\033[1;36m▸ %s\033[0m\n' "$*"; }

# Lit une valeur de build dans project.yml (ex. VIGIE_APP_GROUP).
setting() { grep -E "^[[:space:]]+$1:" project.yml | head -1 | sed -E 's/^[^:]+:[[:space:]]*"?([^"]*)"?[[:space:]]*$/\1/'; }

APP_GROUP="$(setting VIGIE_APP_GROUP)"
FILTER_ID="$(setting VIGIE_FILTER_BUNDLE_ID)"

command -v xcodebuild >/dev/null || { echo "Xcode manque (App Store), puis : sudo xcode-select -s /Applications/Xcode.app"; exit 1; }

if command -v xcodegen >/dev/null; then
    say "Génération du projet Xcode (XcodeGen)"
    xcodegen generate --quiet
elif [ ! -f Vigie.xcodeproj/project.pbxproj ]; then
    say "Génération du projet Xcode (script Python)"
    python3 scripts/generate-xcodeproj.py "$ROOT"
else
    say "Projet Xcode existant utilisé (XcodeGen absent)"
fi

say "Compilation ($CONFIG)"
# On compile sans signer : Xcode refuserait les entitlements réseau sans profil payant.
xcodebuild -project Vigie.xcodeproj -scheme Vigie -configuration "$CONFIG" \
    -derivedDataPath "$BUILD_DIR/DerivedData" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    build | (command -v xcbeautify >/dev/null && xcbeautify || grep -E "error|warning: .*Vigie|BUILD|\*\*")

APP="$BUILD_DIR/DerivedData/Build/Products/$CONFIG/Vigie.app"
EXT="$APP/Contents/Library/SystemExtensions/$FILTER_ID.systemextension"
[ -d "$EXT" ] || { echo "Extension absente de l'app : $EXT"; exit 1; }

say "Signature (identité : $IDENTITY)"
TMP="$(mktemp -d)"
for name in VigieFilter/VigieFilter.entitlements Vigie/Vigie.entitlements; do
    sed "s/\$(VIGIE_APP_GROUP)/$APP_GROUP/g" "$name" > "$TMP/$(basename "$name")"
done
codesign --force --sign "$IDENTITY" --timestamp=none \
    --entitlements "$TMP/VigieFilter.entitlements" "$EXT"
codesign --force --sign "$IDENTITY" --timestamp=none \
    --entitlements "$TMP/Vigie.entitlements" "$APP"
codesign --verify --strict --verbose=1 "$APP"
rm -rf "$TMP"

say "App prête : $APP"

if [ "${1:-}" = "--install" ]; then
    say "Installation dans /Applications"
    pkill -x Vigie 2>/dev/null || true
    sudo rm -rf /Applications/Vigie.app
    sudo cp -R "$APP" /Applications/
    open /Applications/Vigie.app
    say "Vigie est lancée. Clique sur « Installer l'extension » dans le bandeau jaune."
fi
