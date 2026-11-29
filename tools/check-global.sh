#!/bin/sh
# Guards the global skill and agents in global/: genre-neutral (no test-game content) and no pinned models.
set -e
cd "$(dirname "$0")/.."
if grep -rniE "coin|island|rbxassetid|60 ?s round|LastScore" global; then echo "FAIL: game-specific content in global/"; exit 1; fi
if grep -nE "^(model|thinking):" global/agents/*.md; then echo "FAIL: agents must not pin models (the profile is the source of truth)"; exit 1; fi
echo GLOBAL_OK
