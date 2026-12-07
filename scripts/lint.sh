#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
while IFS= read -r f; do
    luac -p "$f"
    echo "ok $f"
done < <(find . -name '*.lua' -not -path './dist/*' -not -path './.release/*' | sort)
if command -v luacheck >/dev/null 2>&1; then
    luacheck .
else
    echo "luacheck not installed: skipped (runs in CI)"
fi
