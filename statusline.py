"""Claude Code status line: live plan usage on one short line.

  Session ▰▰▰▰▰▰▱▱▱▱ 57% · resets 12:10am │ Week 45% │ Context 12%

Session and Week are your account's limits, shared by every window. Each window
only hears about them when it gets a reply, so windows share the newest numbers
through a small file. Context belongs to this window's conversation alone.
No API calls, no tokens: Claude Code passes all of this in.
"""
import json
import os
import sys
import time

CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".state", "usage.json")
LIMITS = ("five_hour", "seven_day")
GREEN, AMBER, RED, DIM, OFF = "\033[32m", "\033[33m", "\033[31m", "\033[2m", "\033[0m"


def valid(x):
    return (isinstance(x, dict)
            and isinstance(x.get("used_percentage"), (int, float))
            and isinstance(x.get("resets_at"), (int, float)))


def newest(a, b):
    """Pick the fresher reading. Usage only rises until a reset, so for the same
    reset time the higher number is the newer one."""
    options = [x for x in (a, b) if valid(x)]
    if not options:
        return None
    return max(options, key=lambda x: (x["resets_at"], x["used_percentage"]))


def obj(x):
    return x if isinstance(x, dict) else {}


def load_cache():
    try:
        with open(CACHE) as f:
            return obj(json.load(f))
    except (OSError, ValueError):
        return {}


def save_cache(data):
    try:
        os.makedirs(os.path.dirname(CACHE), mode=0o700, exist_ok=True)
        tmp = f"{CACHE}.{os.getpid()}"
        with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
            json.dump(data, f)
        os.replace(tmp, CACHE)   # atomic: other windows never read half a file
    except OSError:
        pass


def colour(p):
    return RED if p >= 80 else AMBER if p >= 50 else GREEN


def reset_time(ts):
    t = time.localtime(ts)
    s = time.strftime("%I:%M%p", t).lstrip("0").lower()
    return time.strftime("%a ", t) + s if ts - time.time() > 20 * 3600 else s


def main():
    try:
        data = obj(json.loads(sys.stdin.readline()))
    except ValueError:
        data = {}

    mine = obj(data.get("rate_limits"))
    cache = load_cache()
    limits = {k: newest(mine.get(k), cache.get(k)) for k in LIMITS}
    limits = {k: v for k, v in limits.items() if v}
    if limits != cache:
        save_cache(limits)

    now = time.time()
    parts = []
    five = limits.get("five_hour")
    if five:
        expired = five["resets_at"] <= now          # limit has reset since this reading
        p = 0 if expired else min(100, max(0, round(five["used_percentage"])))
        bar = "▰" * (p // 10) + "▱" * (10 - p // 10)
        when = "" if expired else f" {DIM}· resets {reset_time(five['resets_at'])}{OFF}"
        parts.append(f"Session {colour(p)}{bar} {p}%{OFF}{when}")
    week = limits.get("seven_day")
    if week:
        p = 0 if week["resets_at"] <= now else min(100, max(0, round(week["used_percentage"])))
        parts.append(f"Week {colour(p)}{p}%{OFF}")
    ctx = obj(data.get("context_window")).get("used_percentage")
    if isinstance(ctx, (int, float)):
        p = min(100, max(0, round(ctx)))
        parts.append(f"Context {colour(p)}{p}%{OFF}")

    print(f" {DIM}│{OFF} ".join(parts) or "Usage appears after the first reply")


if __name__ == "__main__":
    main()
