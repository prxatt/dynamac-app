#!/usr/bin/env python3
"""Build a one-app DMG with matching source; public mode fails closed on release gates."""
from pathlib import Path
import time
import argparse
import hashlib
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

root = Path(__file__).resolve().parent.parent

def style_stage(stage, root, dmg):
    """Builds the installer window: dark background, the app and Applications side by side, no clutter.
    Returns True when the DMG was written. Any failure returns False and the plain DMG is made instead."""
    try:
        background = stage / '.background'
        background.mkdir()
        subprocess.run(['swift', str(root / 'scripts/render-dmg-background.swift'), str(background / 'background.png')], check=True, capture_output=True)
        temporary = dmg.with_suffix('.rw.dmg')
        subprocess.run(['hdiutil', 'create', '-volname', 'DynaMac', '-srcfolder', str(stage), '-format', 'UDRW', '-ov', str(temporary)], check=True, capture_output=True)
        attach = subprocess.run(['hdiutil', 'attach', str(temporary), '-readwrite', '-noverify', '-noautoopen', '-nobrowse'], check=True, capture_output=True, text=True)
        mount = next(line.split('\t')[-1] for line in attach.stdout.splitlines() if '/Volumes/' in line)
        try:
            script = f'''
tell application "Finder"
  tell disk "DynaMac"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {{200, 120, 860, 520}}
    set theOptions to the icon view options of container window
    set arrangement of theOptions to not arranged
    set icon size of theOptions to 112
    set text size of theOptions to 13
    set background picture of theOptions to file ".background:background.png"
    set position of item "Dynamac.app" of container window to {{165, 215}}
    set position of item "Applications" of container window to {{495, 215}}
    set position of item "Licenses" of container window to {{165, 345}}
    set position of item "Read Me.txt" of container window to {{495, 345}}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
'''
            subprocess.run(['osascript', '-e', script], check=True, capture_output=True, timeout=60)
            time.sleep(1)
        finally:
            subprocess.run(['hdiutil', 'detach', mount, '-force'], capture_output=True)
        subprocess.run(['hdiutil', 'convert', str(temporary), '-format', 'UDZO', '-o', str(dmg)], check=True, capture_output=True)
        temporary.unlink(missing_ok=True)
        return True
    except Exception as error:  # Finder scripting can be refused; the plain image is still correct.
        print('Styled installer window skipped:', error)
        return False

parser = argparse.ArgumentParser()
parser.add_argument('--app', type=Path, required=True)
parser.add_argument('--preview', action='store_true', help='Local-only preview, not public distribution')
parser.add_argument('--identity', help='Existing Developer ID identity for signing the public DMG')
parser.add_argument('--notary-profile', help='Existing notarytool Keychain profile; never pass a password here')
args = parser.parse_args()
app = args.app.resolve()
if app.name != 'Dynamac.app': parser.error('Expected exactly one Dynamac.app')
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
if info.get('CFBundleIdentifier') != 'com.dynamac.app': parser.error('Wrong app identifier')
sign = subprocess.run(['codesign', '-d', '--verbose=4', str(app)], capture_output=True, text=True, check=True).stderr
if not args.preview:
    if 'Authority=Developer ID Application:' not in sign or 'runtime' not in sign or 'Timestamp=' not in sign:
        parser.error('Public release requires Developer ID, hardened runtime and a secure timestamp. Use --preview only for local inspection.')
    if not args.identity or not args.notary_profile:
        parser.error('Public packaging requires --identity and --notary-profile to sign, notarize and staple the final DMG.')
    subprocess.run(['xcrun', 'stapler', 'validate', str(app)], check=True)
    subprocess.run(['spctl', '--assess', '--type', 'execute', str(app)], check=True)
legal = app / 'Contents/Resources/Legal'
for name in ['LICENSE', 'NOTICES.md', 'THIRD_PARTY_LICENSES', 'Swift-packages.json']:
    if not (legal / name).is_file(): parser.error('Missing bundled legal notice: ' + name)
ats = info.get('NSAppTransportSecurity', {})
if ats.get('NSAllowsArbitraryLoads'): parser.error('Global insecure network allowance is forbidden')
if any((app / 'Contents').rglob('*.debug.dylib')): parser.error('Debug library found in distribution app')

output = root / 'build/distribution.noindex'
output.mkdir(parents=True, exist_ok=True)
version = info['CFBundleShortVersionString']
arch = subprocess.check_output(['lipo', '-archs', str(app / 'Contents/MacOS/Dynamac')], text=True).strip().replace(' ', '-')
label = f'DynaMac-{version}-{arch}' + ('-local-preview' if args.preview else '')
with tempfile.TemporaryDirectory(prefix='dynamac-package-', suffix='.noindex', dir=output) as temporary:
    stage = Path(temporary)
    subprocess.run(['ditto', str(app), str(stage / 'Dynamac.app')], check=True)
    (stage / 'Applications').symlink_to('/Applications')
    (stage / '.metadata_never_index').touch()
    shutil.copytree(legal, stage / 'Licenses')
    readme = 'Drag Dynamac.app to Applications. This is one app with an embedded helper.\n\n'
    if args.preview: readme += 'LOCAL PREVIEW ONLY: locally signed, not Apple-notarized. Do not publish this build or disable Gatekeeper for it.\n\n'
    readme += 'Dynamac is free and open source under the MIT licence (see Licenses). Third-party notices are in Licenses.\n'
    (stage / 'Read Me.txt').write_text(readme)
    dmg = output / (label + '.dmg')
    if dmg.exists(): parser.error('Output already exists; preserve or rename it before repackaging')
    styled = style_stage(stage, root, dmg)
    if not styled:
        subprocess.run(['hdiutil', 'create', '-volname', 'DynaMac', '-srcfolder', str(stage), '-format', 'UDZO', '-ov', str(dmg)], check=True)
    subprocess.run(['hdiutil', 'verify', str(dmg)], check=True)
    if not args.preview:
        subprocess.run(['codesign', '--sign', args.identity, '--timestamp', str(dmg)], check=True)
        result = subprocess.run(['xcrun', 'notarytool', 'submit', str(dmg), '--keychain-profile', args.notary_profile,
                                 '--wait', '--output-format', 'json'], capture_output=True, text=True, check=True)
        if json.loads(result.stdout).get('status') != 'Accepted':
            parser.error('Apple did not accept the DMG. Do not publish it.')
        subprocess.run(['xcrun', 'stapler', 'staple', str(dmg)], check=True)
        subprocess.run(['xcrun', 'stapler', 'validate', str(dmg)], check=True)
    digest = hashlib.sha256(dmg.read_bytes()).hexdigest()
    (output / (dmg.name + '.sha256')).write_text(digest + '  ' + dmg.name + '\n')
    print('Verified package:', dmg)
