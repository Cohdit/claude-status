#!/bin/bash
# Claude Code status line: live plan usage in one short line, e.g.
#   Session ▰▰▰▰▰▰▱▱▱▱ 57% · resets 12:10am │ Week 45% │ Context 23%
# Data comes from Claude Code itself (rate_limits in the status line input): no API calls, no tokens.
# Colours: green under 50%, amber 50-79%, red 80%+.
exec python3 -I -c '
import json, sys, time

try:
    d = json.loads(sys.stdin.read().splitlines()[0])
except Exception:
    print(""); sys.exit()

G, A, R, DIM, OFF = "\033[32m", "\033[33m", "\033[31m", "\033[2m", "\033[0m"

def col(p):
    return R if p >= 80 else A if p >= 50 else G

def pct(v):
    try:
        return max(0, min(100, int(round(float(v)))))
    except Exception:
        return None

def when(ts):
    try:
        t = time.localtime(int(ts))
    except Exception:
        return ""
    s = time.strftime("%I:%M%p", t).lstrip("0").lower()
    if int(ts) - time.time() > 20 * 3600:
        s = time.strftime("%a ", t) + s
    return s

# Each window only learns usage from its own latest reply, so idle windows go stale.
# Share the newest numbers across windows through a small cache file. Usage only goes
# up within a limit window, so for the same reset time the higher number is the newer one.
import os
cache = os.path.join(os.path.expanduser("~/.claude/status-light/.state"), "usage.json")
try:
    shared = json.load(open(cache))
except Exception:
    shared = {}
mine = d.get("rate_limits") or {}
now = time.time()
rl = {}
for k in ("five_hour", "seven_day"):
    a, b = mine.get(k) or {}, shared.get(k) or {}
    def ok(x):
        return isinstance(x.get("resets_at"), (int, float)) and isinstance(x.get("used_percentage"), (int, float))
    best = None
    for x in (a, b):
        if not ok(x):
            continue
        if best is None or x["resets_at"] > best["resets_at"] or (
                x["resets_at"] == best["resets_at"] and x["used_percentage"] > best["used_percentage"]):
            best = x
    if best is not None:
        if best["resets_at"] <= now:          # that limit window has already reset
            best = {"used_percentage": 0, "resets_at": None}
        rl[k] = best
if rl and rl != shared:
    try:
        os.makedirs(os.path.dirname(cache), mode=0o700, exist_ok=True)
        tmp = f"{cache}.{os.getpid()}"
        with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
            json.dump({k: v for k, v in rl.items() if v.get("resets_at")}, f)
        os.replace(tmp, cache)
    except Exception:
        pass

parts = []
five = rl.get("five_hour") or {}
p = pct(five.get("used_percentage"))
if p is not None:
    n = p // 10
    bar = "▰" * n + "▱" * (10 - n)
    r = when(five.get("resets_at"))
    parts.append(f"Session {col(p)}{bar} {p}%{OFF}" + (f" {DIM}· resets {r}{OFF}" if r else ""))
week = rl.get("seven_day") or {}
p = pct(week.get("used_percentage"))
if p is not None:
    parts.append(f"Week {col(p)}{p}%{OFF}")
p = pct((d.get("context_window") or {}).get("used_percentage"))
if p is not None:
    parts.append(f"Context {col(p)}{p}%{OFF}")

print(f" {DIM}│{OFF} ".join(parts) if parts else "Usage: waiting for first reply")
'
