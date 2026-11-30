#!/bin/sh
# Deterministic worker verification (SKILL "Worker verification and routing"): ACCEPT or REJECT <reason>.
# usage: sh tools/verify-worker.sh [--no-check] <allowed-path>...   (run from the game repo root, after the worker returned)
# Rejects: nothing changed; any changed or untracked file outside the allowed paths; tools/check.sh failing.
set -u
run_check=1
[ "${1:-}" = "--no-check" ] && { run_check=0; shift; }
[ $# -ge 1 ] || { echo "usage: verify-worker.sh [--no-check] <allowed-path>..." >&2; exit 2; }
changed="$(git status --porcelain | sed 's/^...//; s/.* -> //')"
[ -n "$changed" ] || { echo "REJECT empty diff: nothing changed (a worker that says completed with no edit)"; exit 1; }
outside=""
for f in $changed; do
	ok=0
	for a in "$@"; do
		a="${a%/}"
		case "$f" in "$a"|"$a"/*) ok=1 ;; esac
	done
	[ $ok -eq 1 ] || outside="$outside $f"
done
[ -z "$outside" ] || { echo "REJECT out-of-surface changes:$outside"; exit 1; }
if [ $run_check -eq 1 ]; then
	bash tools/check.sh >/tmp/verify-worker-check.$$ 2>&1 || { echo "REJECT tools/check.sh failed:"; tail -5 /tmp/verify-worker-check.$$; rm -f /tmp/verify-worker-check.$$; exit 1; }
	rm -f /tmp/verify-worker-check.$$
fi
echo "ACCEPT $(echo "$changed" | wc -l | tr -d ' ') file(s) inside the allowed surface"
