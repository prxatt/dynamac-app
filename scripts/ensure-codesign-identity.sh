#!/bin/zsh
# Read an existing pinned identity. Never generate certificates or alter a keychain.
set -euo pipefail
ROOT="${0:A:h:h}"
IDENTITY="${DYNAMAC_SIGNING_IDENTITY:-$(cat "$ROOT/build/codesign/identity.sha1" 2>/dev/null || true)}"
if [[ ! "$IDENTITY" =~ '^[0-9A-Fa-f]{40}$' ]]; then
    print -u2 'An existing signing certificate SHA-1 must be supplied. No certificate was created.'
    exit 1
fi
if ! security find-identity -p codesigning | /usr/bin/grep -Fiq -- "$IDENTITY"; then
    print -u2 'The pinned identity is unavailable. Restore it; do not rotate it silently.'
    exit 1
fi
print "$IDENTITY"
