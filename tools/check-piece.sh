#!/bin/sh
# Verifies a piece inside a throwaway copy of this starter (the verification bar: a game that contains it).
# usage: sh tools/check-piece.sh <piece-name>
set -eu
name="$1"
root="$(cd "$(dirname "$0")/.." && pwd)"
piece="$root/pieces/$name"
[ -d "$piece/src" ] || { echo "no such piece: $name" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tar -C "$root" --exclude=.git --exclude=pieces --exclude=sourcemap.json -cf - . | tar -C "$tmp" -xf -
cp -R "$piece/src/." "$tmp/src/"
[ -d "$piece/tests" ] && cp -R "$piece/tests/." "$tmp/tests/"
cd "$tmp"
bash tools/check.sh
for spec in $(cd "$piece/tests" 2>/dev/null && ls *.spec.luau 2>/dev/null); do
	lune run "tests/$spec"
done
for spec in tests/InteractionCheck.spec.luau; do lune run "$spec"; done
echo "PIECE_OK $name"
