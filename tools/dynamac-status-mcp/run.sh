#!/bin/bash
# Launch dynamac-status MCP with a resolved Node binary.
# Codex/ChatGPT often spawn with a minimal PATH — never rely on `command -v` alone.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
HOME_DIR="${HOME:-}"
if [[ -z "$HOME_DIR" ]]; then
  HOME_DIR="$(/usr/bin/dscl . -read "/Users/$(/usr/bin/id -un)" NFSHomeDirectory 2>/dev/null | /usr/bin/awk '{print $2}')"
fi

NODE=""
CANDIDATES=(
  "${HOME_DIR}/.local/bin/node"
  "${HOME_DIR}/.hermes/node/bin/node"
  "${HOME_DIR}/.nvm/current/bin/node"
  "${HOME_DIR}/.fnm/current/bin/node"
  "/opt/homebrew/bin/node"
  "/usr/local/bin/node"
  "/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node"
)

# Login-shell lookup (picks up nvm/fnm when PATH was stripped).
if command -v zsh >/dev/null 2>&1; then
  LOGIN_NODE="$(/bin/zsh -lc 'command -v node' 2>/dev/null || true)"
  [[ -n "$LOGIN_NODE" ]] && CANDIDATES+=("$LOGIN_NODE")
fi
PATH_NODE="$(command -v node 2>/dev/null || true)"
[[ -n "$PATH_NODE" ]] && CANDIDATES+=("$PATH_NODE")

for candidate in "${CANDIDATES[@]}"; do
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    NODE="$candidate"
    break
  fi
done

if [[ -z "$NODE" ]]; then
  echo "Node.js is required for LIVE agent status. Install from https://nodejs.org or run: brew install node" >&2
  exit 1
fi

# With a script name (a Claude Code hook or status line) run that script; with none, the MCP server.
SCRIPT="${1:-index.mjs}"
[[ $# -gt 0 ]] && shift
exec "$NODE" "$DIR/$SCRIPT" "$@"
