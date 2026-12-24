#!/bin/zsh
# Reset Accessibility TCC for Dynamac so a fresh grant can stick to /Applications/Dynamac.app
# Usage: ./scripts/reset-accessibility-trust.sh

set -euo pipefail

echo "→ Resetting Accessibility for com.dynamac.app…"
tccutil reset Accessibility com.dynamac.app 2>/dev/null || {
  echo "  (tccutil reset failed — remove Dynamac manually with − in System Settings → Accessibility)"
}

echo "→ Opening Accessibility settings…"
open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility" 2>/dev/null || true

echo ""
echo "Next:"
echo "  1. If Dynamac is listed, click − to remove it"
echo "  2. Open Dynamac (/Applications/Dynamac.app) → Playing → Enable Accessibility"
echo "  3. Turn Dynamac ON when prompted"
echo ""
