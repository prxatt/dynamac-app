#!/bin/zsh
# Explicit local-preview completion. Never publish a local self-signed DMG.
set -euo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT"
APP="$ROOT/build/DerivedData.noindex/Build/Products/Release/Dynamac.app"
export DYNAMAC_BUILD_CONFIGURATION=Release
python3 scripts/sign-local-app.py
python3 scripts/package-dynamac.py --app "$APP" --preview
# Only this app is stopped, after a signed, packaged candidate exists.
pkill -x Dynamac 2>/dev/null || true
python3 scripts/install-local-app.py "$APP"
zsh scripts/clean-dynamac-installs.sh
open /Applications/Dynamac.app
print 'Local preview ready. Public release still requires Developer ID and notarization.'
