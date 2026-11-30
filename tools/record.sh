#!/bin/sh
# Evidence by construction: run a command and append command, exit code and the last lines of output to docs/evidence.log.
# usage: sh tools/record.sh <command> [args...]      Exits with the command's own exit code.
cd "$(dirname "$0")/.." || exit 1
[ $# -ge 1 ] || { echo "usage: record.sh <command> [args...]" >&2; exit 2; }
mkdir -p docs
out="$("$@" 2>&1)"; code=$?
{
	printf '## %s  exit=%s  commit=%s\n$ %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$code" "$(git rev-parse --short HEAD 2>/dev/null || echo none)" "$*"
	printf '%s\n\n' "$out" | tail -12
} >>docs/evidence.log
printf '%s\n' "$out" | tail -3
exit $code
