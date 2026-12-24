#!/usr/bin/env python3
"""Sign a built Dynamac.app for public release: hardened runtime, secure timestamp, every nested code signed
inside-out with your existing Developer ID Application identity. It never creates or changes certificates or Keychain items.

  python3 scripts/sign-developer-id.py --identity "Developer ID Application: Your Name (TEAMID)"
  python3 scripts/sign-developer-id.py --check                     # lists what it would sign, changes nothing
  python3 scripts/sign-developer-id.py --identity SHA1 --local-test  # exercise the steps with a local identity (no timestamp)

Input: build/DerivedData.noindex/Build/Products/Release/Dynamac.app (unsigned Release build).
Output: build/release.noindex/Dynamac.app, ready for scripts/package-dynamac.py.
"""
import argparse
import plistlib
import shutil
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser()
parser.add_argument("--identity", help="Name or SHA-1 of an existing Developer ID Application certificate")
parser.add_argument("--app", type=Path, default=root / "build/DerivedData.noindex/Build/Products/Release/Dynamac.app")
parser.add_argument("--out", type=Path, default=root / "build/release.noindex/Dynamac.app")
parser.add_argument("--check", action="store_true")
parser.add_argument("--local-test", action="store_true", help="Allow a non-Developer-ID identity and skip the timestamp")
args = parser.parse_args()

if not args.app.is_dir():
    sys.exit("Build a Release Dynamac.app first (xcodebuild ... CODE_SIGNING_ALLOWED=NO build).")

def is_macho(path: Path) -> bool:
    if not path.is_file() or path.is_symlink():
        return False
    return b"Mach-O" in subprocess.run(["file", "-b", str(path)], capture_output=True).stdout

source_bundles = sorted({p.resolve() for p in args.app.rglob("*") if p.is_dir() and p.suffix in {".framework", ".app", ".xpc"}},
                        key=lambda p: len(p.parts), reverse=True)
inside = lambda f, b: b in f.parents
loose = sorted({p.resolve() for p in args.app.rglob("*") if is_macho(p)
                and not any(inside(p.resolve(), b) for b in source_bundles)
                and p.resolve() != (args.app / "Contents/MacOS/Dynamac").resolve()}, key=lambda p: len(p.parts), reverse=True)
if args.check:
    print(f"{len(source_bundles)} nested bundles and {len(loose)} loose executables would be signed:")
    for p in loose: print("  loose:", p.relative_to(args.app.resolve()))
    for p in source_bundles: print("  bundle:", p.relative_to(args.app.resolve()))
    sys.exit(0)

if not args.identity:
    sys.exit("Pass --identity with your Developer ID Application certificate (see Xcode > Settings > Accounts > Manage Certificates).")
listing = subprocess.run(["security", "find-identity", *([] if args.local_test else ["-v"]), "-p", "codesigning"], capture_output=True, text=True, check=True).stdout
matching = [line for line in listing.splitlines() if args.identity.upper() in line.upper()]
if not matching:
    sys.exit("That identity is not in your Keychain. This script does not create certificates.")
if not args.local_test and not any("Developer ID Application" in line for line in matching):
    sys.exit("Public releases must use a 'Developer ID Application' certificate; an Apple Development certificate will not notarize.")

if args.out.exists():
    shutil.rmtree(args.out)
args.out.parent.mkdir(parents=True, exist_ok=True)
subprocess.run(["ditto", str(args.app), str(args.out)], check=True)
app = args.out
helper = app / "Contents/XPCServices/DynamacXPCHelper.xpc"
bundles = sorted({p.resolve() for p in app.rglob("*") if p.is_dir() and p.suffix in {".framework", ".app", ".xpc"}}, key=lambda p: len(p.parts), reverse=True)
loose = sorted({p.resolve() for p in app.rglob("*") if is_macho(p)
                and not any(b in p.resolve().parents for b in bundles)
                and p.resolve() != (app / "Contents/MacOS/Dynamac").resolve()}, key=lambda p: len(p.parts), reverse=True)

base = ["codesign", "--force", "--sign", args.identity, "--options", "runtime"]
base += ["--timestamp=none"] if args.local_test else ["--timestamp"]
def sign(path, *extra):
    subprocess.run([*base, *extra, str(path)], check=True)

for path in loose:
    sign(path)
for path in bundles:
    if path == helper.resolve():
        continue
    # Third-party bundles keep the entitlements they ship with (Sparkle's XPC services need theirs).
    sign(path, "--preserve-metadata=entitlements")
app_entitlements = root / "DynamacApp/DynamacApp.entitlements"
if args.local_test:
    # A local certificate has no Team ID, so library validation would refuse the embedded frameworks.
    # Only this test path relaxes it; a Developer ID build shares one Team ID and does not need it.
    values = plistlib.loads(app_entitlements.read_bytes())
    values["com.apple.security.cs.disable-library-validation"] = True
    app_entitlements = args.out.parent / "local-test.entitlements"
    app_entitlements.write_bytes(plistlib.dumps(values))
sign(helper, "--entitlements", str(root / "DynamacXPCHelper/DynamacXPCHelper.entitlements"))
sign(app, "--entitlements", str(app_entitlements))

subprocess.run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app)], check=True)
for path in [app, helper]:
    flags = subprocess.run(["codesign", "-dv", str(path)], capture_output=True, text=True).stderr
    if "runtime" not in flags:
        sys.exit(f"Hardened runtime is missing on {path.name}; do not notarize this build.")
print(f"Signed {app} with hardened runtime{' (local test, no timestamp)' if args.local_test else ' and a secure timestamp'}.")
print("Next: python3 scripts/package-dynamac.py --app", app, "--identity <same identity> --notary-profile <profile>")
