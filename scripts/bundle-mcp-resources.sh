#!/bin/zsh
# Copy dynamac-status-mcp into an app Resources folder with verified dependencies.
# Usage: bundle-mcp-resources.sh <destination-directory>

set -euo pipefail

DST="${1:?destination directory required}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${ROOT}/tools/dynamac-status-mcp"
SDK_REL="node_modules/@modelcontextprotocol/sdk/package.json"
ZOD_REL="node_modules/zod/package.json"
LOCK_REL="node_modules/proper-lockfile/package.json"
DST_SDK="${DST}/${SDK_REL}"
DST_ZOD="${DST}/${ZOD_REL}"

mcp_deps_ready() {
  [[ -f "${1}/${SDK_REL}" && -f "${1}/${ZOD_REL}" && -f "${1}/${LOCK_REL}" ]]
}

if [[ ! -d "$SRC" ]]; then
  echo "error: tools/dynamac-status-mcp not found" >&2
  exit 1
fi

if ! command -v npm >/dev/null 2>&1; then
  echo "error: npm is required to bundle dynamac-status-mcp (install Node or run npm install in tools/dynamac-status-mcp)" >&2
  exit 1
fi

mkdir -p "$DST"
cp "${SRC}/status-store.mjs" "${SRC}/claude-code-hook.mjs" "${SRC}/claude-code-statusline.mjs" "${SRC}/claude-local-usage.mjs" "${SRC}/claude-local-usage-run.mjs" "${SRC}/index.mjs" "${SRC}/package.json" "${SRC}/run.sh" "$DST/"
if [[ -f "${SRC}/package-lock.json" ]]; then
  cp "${SRC}/package-lock.json" "$DST/"
else
  echo "error: tools/dynamac-status-mcp/package-lock.json missing — run npm install in tools/dynamac-status-mcp" >&2
  exit 1
fi
chmod +x "${DST}/run.sh"

rm -rf "${DST}/node_modules"
(cd "$DST" && npm ci --omit=dev --ignore-scripts --no-fund --no-audit --silent)

if ! mcp_deps_ready "$DST"; then
  echo "error: MCP bundle dependencies incomplete after npm ci" >&2
  exit 1
fi

python3 "${ROOT}/scripts/bundle-release-notices.py" "${DST:h}/Legal"
