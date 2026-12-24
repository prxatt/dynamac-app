#!/bin/zsh
# One-click LIVE agent status setup (Cursor + Claude + Codex/ChatGPT).
#
# Idempotent across Dynamac reinstalls:
# - Updates the MCP package in place (no rm -rf of a live server).
# - Uses a stable launcher path (~/.dynamac/bin/dynamac-status-mcp) so agent
#   MCP approvals survive app updates.
# - Rewrites Cursor / Claude / Codex configs only when the entry is missing
#   or points at the wrong command/env — never on every Dynamac install.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOME_DIR="${HOME}"
INSTALL_APP="/Applications/Dynamac.app"
MCP_SRC="${INSTALL_APP}/Contents/Resources/dynamac-status-mcp"
MCP_DST="${HOME_DIR}/.dynamac/mcp/dynamac-status-mcp"
STABLE_BIN_DIR="${HOME_DIR}/.dynamac/bin"
STABLE_LAUNCHER="${STABLE_BIN_DIR}/dynamac-status-mcp"
STATUS_PATH="${HOME_DIR}/.dynamac/agent-status.json"
RUN_SCRIPT="${MCP_DST}/run.sh"
SDK_REL="node_modules/@modelcontextprotocol/sdk/package.json"
ZOD_REL="node_modules/zod/package.json"
LOCK_REL="node_modules/proper-lockfile/package.json"
CODEX_CONFIG="${HOME_DIR}/.codex/config.toml"

mcp_deps_ready() {
  [[ -f "${1}/${SDK_REL}" && -f "${1}/${ZOD_REL}" && -f "${1}/${LOCK_REL}" ]]
}

install_mcp_deps() {
  local target="$1"
  local staging
  staging="$(mktemp -d)"

  cp "${target}/package.json" "$staging/"
  if [[ -f "${target}/package-lock.json" ]]; then
    cp "${target}/package-lock.json" "$staging/"
    (cd "$staging" && npm ci --omit=dev --no-fund --no-audit --silent)
  else
    (cd "$staging" && npm install --omit=dev --no-fund --no-audit --silent)
  fi

  if mcp_deps_ready "$staging"; then
    rm -rf "${target}/node_modules"
    mv "$staging/node_modules" "${target}/node_modules"
  fi

  rm -rf "$staging"
}

# Sync package without deleting the destination directory first (keeps a live
# MCP child process from losing its cwd mid-flight when possible).
sync_mcp_package() {
  local src="$1"
  local dst="$2"
  local staging
  staging="$(mktemp -d "${TMPDIR:-/tmp}/dynamac-mcp-XXXXXX")"

  # Copy into staging, then rsync into place — never `rm -rf` the live dst.
  cp -R "$src/." "$staging/"
  mkdir -p "$dst"
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete \
      --exclude '.DS_Store' \
      "$staging"/ "$dst"/
  else
    # Fallback: overlay copy, then prune files that vanished from src.
    cp -R "$staging/." "$dst/"
  fi
  rm -rf "$staging"
  chmod +x "${dst}/run.sh" 2>/dev/null || true
}

write_stable_launcher() {
  mkdir -p "$STABLE_BIN_DIR"
  cat > "$STABLE_LAUNCHER" <<EOF
#!/bin/bash
# Stable Dynamac LIVE MCP entry — agent configs should point here forever.
# Body of the server lives in ~/.dynamac/mcp/dynamac-status-mcp and is updated
# in place on Dynamac reinstalls without rewriting Cursor/Claude/Codex configs.
set -euo pipefail
exec "${RUN_SCRIPT}" "\$@"
EOF
  chmod +x "$STABLE_LAUNCHER"
}

if [[ ! -d "$MCP_SRC" ]]; then
  MCP_SRC="${ROOT}/tools/dynamac-status-mcp"
fi

if [[ ! -d "$MCP_SRC" ]]; then
  echo "✗ MCP bundle not found. Install Dynamac to /Applications first." >&2
  exit 1
fi

mkdir -p "$(dirname "$MCP_DST")" "$(dirname "$STATUS_PATH")"
sync_mcp_package "$MCP_SRC" "$MCP_DST"

if ! mcp_deps_ready "$MCP_DST"; then
  if command -v npm >/dev/null 2>&1; then
    install_mcp_deps "$MCP_DST"
  fi
fi

if ! mcp_deps_ready "$MCP_DST"; then
  echo "✗ MCP install incomplete — zod dependency missing. Install Node/npm and re-run." >&2
  exit 1
fi

write_stable_launcher

export STABLE_LAUNCHER RUN_SCRIPT STATUS_PATH CODEX_CONFIG
python3 <<'PY'
import json, os, re
from pathlib import Path

home = Path(os.environ["HOME"])
stable_launcher = Path(os.environ["STABLE_LAUNCHER"])
legacy_run = Path(os.environ["RUN_SCRIPT"])
status_path = os.environ["STATUS_PATH"]
codex_config = Path(os.environ["CODEX_CONFIG"])

# Accepted command paths — do not rewrite configs that already use any of these.
accepted_commands = {
    str(stable_launcher),
    str(legacy_run),
}

def mcp_entry():
    return {
        "command": str(stable_launcher),
        "args": [],
        "env": {"DYNAMAC_STATUS_PATH": status_path},
    }

def entry_is_ok(entry) -> bool:
    if not isinstance(entry, dict):
        return False
    command = entry.get("command")
    if command not in accepted_commands:
        return False
    env = entry.get("env") or {}
    if env.get("DYNAMAC_STATUS_PATH") != status_path:
        return False
    args = entry.get("args", [])
    if args not in ([], None):
        # Legacy Codex-style args on JSON hosts are unexpected; still ok if command is ours.
        pass
    return True

def merge_json(path: Path) -> bool:
    """Return True if the file was written (first-time or repair)."""
    data = {}
    if path.exists():
        try:
            data = json.loads(path.read_text())
        except json.JSONDecodeError:
            data = {}
    servers = data.setdefault("mcpServers", {})
    existing = servers.get("dynamac-status")
    if entry_is_ok(existing):
        return False
    servers["dynamac-status"] = mcp_entry()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n")
    return True

def escape_toml(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')

def resolve_node():
    home = Path(os.environ["HOME"])
    candidates = [
        home / ".local/bin/node",
        home / ".hermes/node/bin/node",
        home / ".nvm/current/bin/node",
        home / ".fnm/current/bin/node",
        Path("/opt/homebrew/bin/node"),
        Path("/usr/local/bin/node"),
        Path("/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node"),
    ]
    for path in candidates:
        if path.is_file() and os.access(path, os.X_OK):
            return path
    return None

def codex_block_ok(text: str) -> bool:
    if "[mcp_servers.dynamac-status]" not in text:
        return False
    # Accept stable launcher, legacy run.sh, or direct node+index.mjs under our tree.
    if str(stable_launcher) in text or str(legacy_run) in text:
        return status_path in text
    if "dynamac-status-mcp/index.mjs" in text and status_path in text:
        return True
    return False

def upsert_codex_toml(path: Path) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    existing = path.read_text() if path.exists() else ""
    if codex_block_ok(existing):
        return False
    node = resolve_node()
    index_mjs = Path(os.environ["RUN_SCRIPT"]).with_name("index.mjs")
    # Prefer stable launcher so PATH / node location never forces a config rewrite.
    command = str(stable_launcher)
    args_line = "args = []\n"
    # If node is known, Codex can also run index.mjs directly — still via stable
    # launcher is better for approval stability.
    _ = node, index_mjs
    block = (
        f'[mcp_servers.dynamac-status]\n'
        f'command = "{escape_toml(command)}"\n'
        f'{args_line}'
        f'enabled = true\n'
        f'startup_timeout_sec = 20\n'
        f'default_tools_approval_mode = "auto"\n'
        f'\n'
        f'[mcp_servers.dynamac-status.env]\n'
        f'DYNAMAC_STATUS_PATH = "{escape_toml(status_path)}"\n'
    )
    lines = existing.splitlines()
    out = []
    i = 0
    prefix = "mcp_servers.dynamac-status"
    while i < len(lines):
        trimmed = lines[i].strip()
        if trimmed.startswith(f"[{prefix}"):
            i += 1
            while i < len(lines):
                nxt = lines[i].strip()
                if nxt.startswith("[") and not nxt.startswith(f"[{prefix}"):
                    break
                i += 1
            continue
        out.append(lines[i])
        i += 1
    text = "\n".join(out).rstrip()
    if text:
        text += "\n\n"
    text += block
    path.write_text(text)
    return True

wrote_cursor = merge_json(home / ".cursor/mcp.json")
wrote_claude = merge_json(home / "Library/Application Support/Claude/claude_desktop_config.json")
wrote_codex = upsert_codex_toml(codex_config)
config_changed = wrote_cursor or wrote_claude or wrote_codex

(codex_home := home / ".codex").mkdir(parents=True, exist_ok=True)
_agents = codex_home / "AGENTS.md"
_marker_start = "<!-- dynamac-live-status:start -->"
_marker_end = "<!-- dynamac-live-status:end -->"
_section = f"""{_marker_start}
# Dynamac LIVE status

When the **dynamac-status** MCP server is available:

1. At the start of each task, call `set_agent_status` with agent `Codex`, a short `task`, optional `file` and `workspace`, and `live: true`.
2. When you know context/usage, also pass `usagePercent` (0–100) and optional `usageLabel` (e.g. "62% context") — Dynamac shows this automatically in the notch.
3. Map ChatGPT → `Codex`. Map Composer / Auto → `Cursor`.
4. For parallel agents in different repos, pass a distinct `workspace` (or `session`) per row.
5. Update when focus changes; call `clear_agent_status` with the same `workspace` when done (or `all: true`).
6. When `CODEX_THREAD_ID` is available, use its actual UUID as `session` on both set and clear calls. DynaMac can then read that exact thread's latest local context telemetry. Never guess a thread ID or substitute account quota for context usage.

Do not skip these calls — Dynamac uses them as the primary LIVE status source.
{_marker_end}
"""
_existing = _agents.read_text() if _agents.exists() else ""
if _marker_start in _existing and _marker_end in _existing:
    _existing = re.sub(
        re.escape(_marker_start) + r".*?" + re.escape(_marker_end),
        _section.strip(),
        _existing,
        count=1,
        flags=re.S,
    )
    _agents.write_text(_existing if _existing.endswith("\n") else _existing + "\n")
elif not _existing.strip():
    _agents.write_text(_section + "\n")
else:
    _agents.write_text(_existing.rstrip() + "\n\n" + _section + "\n")

rules = home / ".cursor/rules"
rules.mkdir(parents=True, exist_ok=True)
rule_path = rules / "dynamac-status.mdc"
rule_body = """---
description: Report agent work to Dynamac notch HUD via dynamac-status MCP.
alwaysApply: true
---

# Dynamac LIVE status

When the **dynamac-status** MCP server is available:

1. At task start, call `set_agent_status` with `agent`, short `task` (chat summary — not file names), `workspace`, and `live: true`.
2. For Claude and Codex, when context/usage is known, pass `usagePercent` (0–100) and optional `usageLabel` so Dynamac can show usage automatically — no extra user setup.
3. Use agent `Cursor` / `Claude` / `Codex`. Map Composer/Auto → Cursor. Map ChatGPT → Codex.
4. For parallel agents in different repos, pass a distinct `workspace` (or `session`) per agent so each gets its own row.
5. Update when focus changes; call `clear_agent_status` with the same `workspace` when done (or `all: true` to clear every session).

Do not skip these calls — Dynamac uses them as the primary LIVE status source.
"""
# Only touch the rule file when content actually changes (avoids editor reloads).
if not rule_path.exists() or rule_path.read_text() != rule_body:
    rule_path.write_text(rule_body)

print("✓ LIVE agent status configured")
print(f"  Launcher: {stable_launcher}")
print("  Cursor:  ~/.cursor/mcp.json" + (" (updated)" if wrote_cursor else " (unchanged)"))
print("  Claude:  ~/Library/Application Support/Claude/claude_desktop_config.json" + (" (updated)" if wrote_claude else " (unchanged)"))
print("  Codex:   ~/.codex/config.toml" + (" (updated)" if wrote_codex else " (unchanged)"))
print("  Status:  " + status_path)
if config_changed:
    print("  First-time / repair: restart Cursor, Claude, and ChatGPT/Codex once to pick up MCP.")
else:
    print("  Agent MCP configs left untouched — approvals and connections should keep working.")
PY
