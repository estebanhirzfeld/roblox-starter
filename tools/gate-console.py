"""gate-console.py: deterministic gates 1 (console) and 3 (performance proxy) from raw playtest artifacts.

Run:  python3 -I tools/gate-console.py --console console.txt [--stats stats.json] [--json]
Gate 1 passes when there are no error lines and no warning repeated REPEAT_LIMIT+ times (digits and ids normalized).
Gate 3 reads stats.json with either {"p95_ms": n, "worst_ms": n} or {"frames_ms": [n, ...]} and applies p95 <= 20, worst <= 33.3.
A missing file is `unverified` (never pass). Exit 0 only when every requested gate passes. The performance figure is a
desktop-Studio proxy, never phone proof. The stats.json schema is an assumption until a real run produces one.
"""
import argparse
import json
import re
import sys

REPEAT_LIMIT = 3
ERROR = re.compile(r"\b(error|exception|failed|stack begin)\b", re.I)
WARNING = re.compile(r"\bwarn(ing)?\b|failed due to", re.I)


def normalize(line):
    line = re.sub(r"^\s*\d{1,2}:\d{2}:\d{2}(\.\d+)?\s*", "", line)  # leading timestamp
    return re.sub(r"\d+", "#", line.strip())


def gate_console(text):
    errors, warnings = [], {}
    for line in text.splitlines():
        if not line.strip():
            continue
        if ERROR.search(line) and not WARNING.search(line):
            errors.append(line.strip()[:200])
        elif WARNING.search(line) or "failed due to" in line.lower():
            key = normalize(line)
            warnings[key] = warnings.get(key, 0) + 1
    repeated = {k[:200]: n for k, n in warnings.items() if n >= REPEAT_LIMIT}
    return {"gate": 1, "verdict": "pass" if not errors and not repeated else "fail", "errors": errors[:10], "repeatedWarnings": repeated}


def percentile(values, p):
    s = sorted(values)
    return s[min(len(s) - 1, max(0, int(round(p / 100 * len(s) + 0.5)) - 1))]


def gate_perf(stats):
    if "frames_ms" in stats and stats["frames_ms"]:
        p95, worst = percentile(stats["frames_ms"], 95), max(stats["frames_ms"])
    elif "p95_ms" in stats and "worst_ms" in stats:
        p95, worst = stats["p95_ms"], stats["worst_ms"]
    else:
        return {"gate": 3, "verdict": "unverified", "reason": "stats.json has neither frames_ms nor p95_ms/worst_ms"}
    ok = p95 <= 20 and worst <= 33.3
    return {"gate": 3, "verdict": "pass" if ok else "fail", "p95_ms": round(p95, 2), "worst_ms": round(worst, 2), "note": "desktop-Studio proxy, not phone proof"}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--console")
    p.add_argument("--stats")
    p.add_argument("--json", action="store_true")
    a = p.parse_args()
    results = []
    for kind, path, fn in (("console", a.console, None), ("stats", a.stats, None)):
        if path is None:
            continue
        try:
            raw = open(path).read()
        except OSError:
            results.append({"gate": 1 if kind == "console" else 3, "verdict": "unverified", "reason": f"cannot read {path}"})
            continue
        try:
            results.append(gate_console(raw) if kind == "console" else gate_perf(json.loads(raw)))
        except ValueError:
            results.append({"gate": 3, "verdict": "unverified", "reason": "stats.json is not valid JSON"})
    if not results:
        print("give --console and/or --stats", file=sys.stderr)
        return 2
    if a.json:
        print(json.dumps(results, indent=1, sort_keys=True))
    else:
        for r in results:
            print(f"gate {r['gate']}: {r['verdict']}" + "".join(f"\n  {k}: {v}" for k, v in r.items() if k not in ("gate", "verdict") and v))
    return 0 if all(r["verdict"] == "pass" for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
