#!/bin/sh
# Fills the worker handoff packet from files instead of retyping it (SKILL "Handoff packet").
# usage: sh tools/handoff.sh <role> "<task in one or two sentences>" <allowed-path>... [--section "<contracts heading>"]
# Prints Markdown to stdout: role, task, ## Allowed edit surfaces, the named contracts section verbatim, read order, check command, return block.
set -eu
cd "$(dirname "$0")/.."
[ $# -ge 3 ] || { echo 'usage: handoff.sh <role> "<task>" <allowed-path>... [--section "<contracts heading>"]' >&2; exit 2; }
role="$1"; task="$2"; shift 2
section=""; paths=""
while [ $# -gt 0 ]; do
	if [ "$1" = "--section" ]; then section="${2:-}"; shift 2; else paths="$paths
- $1"; shift; fi
done
[ -n "$paths" ] || { echo "at least one allowed path is required" >&2; exit 2; }
echo "# Task for $role"
echo
echo "$task"
echo
echo "## Allowed edit surfaces$paths"
echo
echo "## Read in this order"
for f in docs/contracts.md art/style.json assets/manifest.json; do [ -f "$f" ] && echo "- $f"; done
if [ -n "$section" ]; then
	[ -f docs/contracts.md ] || { echo "docs/contracts.md not found" >&2; exit 1; }
	body="$(awk -v h="$section" 'BEGIN{h=tolower(h)} f && /^#/ {exit} {line=tolower($0); sub(/^#+ */,"",line); if (!f && $0 ~ /^#/ && line==h) f=1} f {print}' docs/contracts.md)"
	[ -n "$body" ] || { echo "section \"$section\" not found in docs/contracts.md (headings: $(grep '^#' docs/contracts.md | tr '\n' ';'))" >&2; exit 1; }
	echo
	echo "## Contracts: $section (verbatim)"
	echo "$body"
fi
echo
echo "## Check before returning"
echo '`bash tools/check.sh` must end CHECK_OK. The parent will run `sh tools/verify-worker.sh <allowed paths>`: an empty or out-of-surface diff is rejected.'
echo
echo "## Return"
echo 'status: completed | partial | blocked; files_changed; diff_stat; checks (observed result); risks.'
