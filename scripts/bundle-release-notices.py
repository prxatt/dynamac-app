#!/usr/bin/env python3
"""Collect exact dependency license texts before signing; never touch credentials."""
from pathlib import Path
import json
import shutil
import sys

root = Path(__file__).resolve().parent.parent
destination = Path(sys.argv[1]).resolve()
destination.mkdir(parents=True, exist_ok=True)
def copy_notice(source, target):
    # Some checkout licenses are read-only. Do not carry that mode into build outputs.
    target.unlink(missing_ok=True)
    target.write_bytes(source.read_bytes())
    target.chmod(0o644)
for name in ['LICENSE', 'NOTICES.md', 'THIRD_PARTY_LICENSES', 'SECURITY.md']:
    copy_notice(root / name, destination / name)
resolved = root / 'Dynamac.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
pins = json.loads(resolved.read_text())['pins']
checkouts = root / 'build/DerivedData.noindex/SourcePackages/checkouts'
if not checkouts.is_dir():
    checkouts = root / 'build/DerivedData/SourcePackages/checkouts'
lookup = {p.name.lower(): p for p in checkouts.iterdir() if p.is_dir()}
manifest = []
for pin in pins:
    checkout = lookup.get(pin['identity'].lower())
    if checkout is None:
        sys.exit('Missing license checkout: ' + pin['identity'])
    licenses = [p for p in checkout.iterdir() if p.is_file() and not p.is_symlink() and p.name.lower().startswith(('license', 'copying', 'notice'))]
    if not licenses:
        sys.exit('Missing dependency license: ' + pin['identity'])
    folder = destination / 'Swift' / pin['identity']
    folder.mkdir(parents=True, exist_ok=True)
    for path in licenses:
        copy_notice(path, folder / path.name)
    manifest.append({'name': pin['identity'], 'origin': pin['location'], **pin['state']})
(destination / 'Swift-packages.json').write_text(json.dumps(manifest, indent=2) + '\n')
node = destination.parent / 'dynamac-status-mcp/node_modules'
if node.is_dir():
    for path in node.rglob('*'):
        if path.is_file() and not path.is_symlink() and path.name.lower().startswith(('license', 'copying', 'notice')):
            target = destination / 'Node' / path.relative_to(node)
            target.parent.mkdir(parents=True, exist_ok=True)
            copy_notice(path, target)
print('Bundled GPL, upstream and ' + str(len(manifest)) + ' Swift dependency notices.')
