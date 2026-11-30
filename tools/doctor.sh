#!/bin/sh
# Pre-flight before any Studio stage (SKILL "Rojo-alive probe"). Prints one line per check and DOCTOR_OK or DOCTOR_FAIL.
# usage: sh tools/doctor.sh      Checks tools on PATH, rojo serve running, project file valid. Studio itself is not touched.
export PATH="$HOME/.local/bin:$PATH"
cd "$(dirname "$0")/.." || exit 1
fail=0
for t in rojo luau-lsp selene stylua lune curl python3; do
	if command -v "$t" >/dev/null 2>&1; then echo "ok   tool $t"; else echo "FAIL tool $t not on PATH"; fail=1; fi
done
if pgrep -f "rojo serve" >/dev/null 2>&1; then echo "ok   rojo serve is running"; else echo "FAIL rojo serve is not running (human starts it; agents never do unless asked)"; fail=1; fi
if rojo build default.project.json -o "${TMPDIR:-/tmp}/doctor-$$.rbxlx" >/dev/null 2>&1; then echo "ok   default.project.json builds"; else echo "FAIL default.project.json does not build"; fail=1; fi
rm -f "${TMPDIR:-/tmp}/doctor-$$.rbxlx"
if [ -f globalTypes.d.luau ]; then echo "ok   globalTypes.d.luau present"; else echo "warn globalTypes.d.luau missing (check.sh fetches it)"; fi
[ $fail -eq 0 ] && echo DOCTOR_OK || { echo DOCTOR_FAIL; exit 1; }
