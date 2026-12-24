#!/usr/bin/env python3
"""Replace only the canonical app after verified staging, with rollback on failure."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

source = Path(sys.argv[1]).resolve()
installed = Path('/Applications/Dynamac.app')
if source.name != 'Dynamac.app' or not source.is_dir() or source == installed:
    sys.exit('Expected a built Dynamac.app outside Applications.')
stage = Path(tempfile.mkdtemp(prefix='dynamac-install-', dir='/Applications'))
next_app = stage / 'Dynamac.app'
backup = stage / 'previous.app'
try:
    subprocess.run(['ditto', str(source), str(next_app)], check=True)
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(next_app)], check=True)
    if installed.exists(): installed.rename(backup)
    try:
        next_app.rename(installed)
        subprocess.run(['codesign', '--verify', '--deep', '--strict', str(installed)], check=True)
    except Exception:
        if installed.exists(): installed.rename(stage / 'failed.app')
        if backup.exists(): backup.rename(installed)
        raise
    subprocess.run(['/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister', '-f', str(installed)], check=True)
    shutil.rmtree(stage)
except Exception:
    print('Staging retained for recovery:', stage, file=sys.stderr)
    raise
