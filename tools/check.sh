#!/bin/sh
# Type check (Roblox definitions) + lint + format. Run from repo root.
set -e
export PATH="$HOME/.local/bin:$PATH"

if [ ! -f globalTypes.d.luau ]; then
	curl -fsSL "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -o globalTypes.d.luau
fi

rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json --ignore='Packages/**' src
selene src
stylua --check src tests
echo CHECK_OK
