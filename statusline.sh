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

parts = []
rl = d.get("rate_limits") or {}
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
