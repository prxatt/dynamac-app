#!/bin/zsh
# Explicit local development install. Stable signing, no TCC resets.
set -euo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT"
DERIVED="$ROOT/build/DerivedData.noindex"
mkdir -p "$ROOT/build"
export DYNAMAC_SIGNING_IDENTITY="$(zsh "$ROOT/scripts/ensure-codesign-identity.sh")"
xcodebuild -project Dynamac.xcodeproj -scheme Dynamac -configuration Release -destination 'platform=macOS' -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO SWIFT_OPTIMIZATION_LEVEL=-O build > "$ROOT/build/run-build.log" 2>&1
export DYNAMAC_BUILD_CONFIGURATION=Release
export DYNAMAC_DERIVED_DATA="$DERIVED"
python3 "$ROOT/scripts/sign-local-app.py"
# Only DynaMac's own process is stopped when this install script is explicitly invoked.
pkill -x Dynamac 2>/dev/null || true
python3 "$ROOT/scripts/install-local-app.py" "$DERIVED/Build/Products/Release/Dynamac.app"
open /Applications/Dynamac.app
