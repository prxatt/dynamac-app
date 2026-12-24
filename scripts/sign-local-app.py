#!/usr/bin/env python3
"""Sign local updates with an existing, stable identity. Never create a certificate."""
import os
from pathlib import Path
import re
import subprocess
import sys

root = Path(__file__).resolve().parent.parent
configuration = os.environ.get("DYNAMAC_BUILD_CONFIGURATION", "Debug")
if configuration not in {"Debug", "Release"}:
    sys.exit("DYNAMAC_BUILD_CONFIGURATION must be Debug or Release.")
app = Path(os.environ.get("DYNAMAC_DERIVED_DATA", str(root / "build/DerivedData.noindex"))) / "Build/Products" / configuration / "Dynamac.app"
identity_file = root / "build/codesign/identity.sha1"
identity = os.environ.get("DYNAMAC_SIGNING_IDENTITY")
if not identity and identity_file.exists():
    identity = identity_file.read_text().strip()
if not identity or not re.fullmatch(r"[0-9A-Fa-f]{40}", identity):
    sys.exit("Set DYNAMAC_SIGNING_IDENTITY to an existing certificate SHA-1, or save it in build/codesign/identity.sha1.")
identity = identity.upper()
if not app.is_dir():
    sys.exit("Build DynaMac before signing.")
available = subprocess.run(["security", "find-identity", "-p", "codesigning"], capture_output=True, text=True, check=True).stdout
if identity not in available.upper():
    sys.exit("The pinned signing identity is unavailable. Restore it; do not generate a replacement silently.")

# Canonical paths remove framework alias duplicates. Sign children before parents.
bundles = {p.resolve() for p in app.rglob("*") if p.is_dir() and p.suffix in {".framework", ".app", ".xpc"}}
dylibs = {p.resolve() for p in app.rglob("*.dylib") if p.is_file()}
helper = app / "Contents/XPCServices/DynamacXPCHelper.xpc"
if "--check" in sys.argv:
    print(f"Pinned identity: {identity}; {len(bundles)} nested bundles, {len(dylibs)} dylibs. No changes made.")
    sys.exit(0)

def run(*args):
    subprocess.run(args, check=True)

def valid(path):
    return subprocess.run(["codesign", "--verify", "--deep", "--strict", str(path)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0

for path in sorted(dylibs, key=lambda p: len(p.parts), reverse=True):
    if not valid(path):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", str(path))
for path in sorted(bundles, key=lambda p: len(p.parts), reverse=True):
    if path == helper.resolve():
        continue
    if not valid(path):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", "--preserve-metadata=entitlements,flags,requirements", str(path))

run("codesign", "--force", "--sign", identity, "--timestamp=none", "--entitlements", str(root / "DynamacXPCHelper/DynamacXPCHelper.entitlements"), str(helper))
run("codesign", "--force", "--sign", identity, "--timestamp=none", "--entitlements", str(root / "DynamacApp/DynamacApp.entitlements"), str(app))
run("codesign", "--verify", "--deep", "--strict", str(app))
for path in [helper, app]:
    result = subprocess.run(["codesign", "-d", "-r-", str(path)], capture_output=True, text=True, check=True)
    requirement = result.stdout + result.stderr
    if f'certificate root = H"{identity.lower()}"' not in requirement:
        sys.exit("The app or Helper does not match the pinned signing identity.")
print("Signed and verified DynaMac with its pinned identity.")
