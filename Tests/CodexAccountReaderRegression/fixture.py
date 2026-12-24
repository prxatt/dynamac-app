#!/usr/bin/env python3
"""Local fake app-server. No authentication, networking, projects or user files."""
import json
import sys
import time
from pathlib import Path

mode = Path(sys.argv[0]).stem

def emit(row):
    print(json.dumps(row), flush=True)

for line in sys.stdin:
    row = json.loads(line)
    if row.get('method') == 'initialize':
        emit({'id': row['id'], 'result': {}})
    elif row.get('method') == 'account/rateLimits/read':
        if mode == 'timeout':
            time.sleep(4)
        elif mode == 'malformed':
            print('{broken', flush=True)
            continue
        elif mode == 'delayed':
            time.sleep(0.5)
        used = 98 if mode in ('account-switch', 'delayed') else 11
        result = {'rateLimitsByLimitId': {'codex': {
            'primary': {'usedPercent': used, 'windowDurationMins': 300, 'resetsAt': time.time() + 600}
        }}}
        if mode == 'account-switch':
            # Both messages arrive in one chunk, including a response for the previous identity.
            print(json.dumps({'method': 'account/updated', 'params': {'authMode': None}}) + '\n' +
                  json.dumps({'id': row['id'], 'result': result}), flush=True)
        else:
            emit({'id': row['id'], 'result': result})
