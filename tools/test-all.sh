#!/bin/sh
# One command for everything deterministic in this repo: type check + lint + format, every Lune spec, every piece.
# usage: sh tools/test-all.sh      Final line: ALL_OK (exit 0) or ALL_FAIL <step> (exit 1).
cd "$(dirname "$0")/.." || exit 1
step() { printf '%s ... ' "$1"; shift; if out="$("$@" 2>&1)"; then echo ok; else echo FAIL; echo "$out" | tail -8; echo "ALL_FAIL $name"; exit 1; fi; }
name=check; step "check.sh" bash tools/check.sh
for spec in tests/*.spec.luau; do [ -f "$spec" ] || continue; name="$spec"; step "$spec" lune run "$spec"; done
for p in pieces/*/; do [ -d "$p" ] || continue; name="piece $(basename "$p")"; step "piece $(basename "$p")" sh tools/check-piece.sh "$(basename "$p")"; done
for t in tools/test_*.py; do [ -f "$t" ] || continue; name="$t"; step "$t" python3 -B -I "$t"; done
echo ALL_OK
