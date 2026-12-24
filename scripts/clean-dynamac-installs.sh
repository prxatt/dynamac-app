#!/bin/zsh
# Remove only obsolete generated app bundles from this repository.
set -euo pipefail
ROOT="${0:A:h:h}"
# Keep a verified canonical installation before touching development artifacts.
codesign --verify --deep --strict /Applications/Dynamac.app
for configuration in Debug Release; do
    artifact="$ROOT/build/DerivedData/Build/Products/$configuration/Dynamac.app"
    if [[ -d "$artifact" ]]; then
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$artifact" || true
        rm -rf -- "$artifact"
    fi
done
mkdir -p "$ROOT/build"
touch "$ROOT/build/.metadata_never_index"
print 'Removed obsolete repository build apps. Installed app, user data, permissions and certificates were preserved.'
