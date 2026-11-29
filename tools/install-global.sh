#!/bin/sh
# Installs the versioned global skill and agents into Gentle Shell. Backs up the installed copies first.
set -e
cd "$(dirname "$0")/.."
sh tools/check-global.sh
SKILL_DIR="$HOME/.agents/skills/roblox-gentle-pipeline"
AGENT_DIR="$HOME/.gentle-shell/agent/agents"
BAK="$AGENT_DIR/.bak-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BAK" "$SKILL_DIR"
cp "$SKILL_DIR/SKILL.md" "$BAK/pipeline-SKILL.md" 2>/dev/null || true
cp "$AGENT_DIR"/roblox-*.md "$BAK/" 2>/dev/null || true
cp global/skills/roblox-gentle-pipeline/SKILL.md "$SKILL_DIR/SKILL.md"
cp global/agents/roblox-*.md "$AGENT_DIR/"
echo "installed; previous copies in $BAK"
