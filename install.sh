#!/bin/bash
# Install:    bash ~/.claude/status-light/install.sh
# Uninstall:  bash ~/.claude/status-light/install.sh --uninstall
set -euo pipefail

DIR="$HOME/.claude/status-light"
SETTINGS="$HOME/.claude/settings.json"
[ -f "$DIR/status-light.sh" ] || { echo "Clone this repo to $DIR first."; exit 1; }
command -v python3 >/dev/null || { echo "python3 is needed (run: xcode-select --install)."; exit 1; }

mkdir -p "$DIR/.state" && chmod 700 "$DIR/.state"
chmod +x "$DIR/status-light.sh"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
[ -f "$SETTINGS.bak-statuslight" ] || cp "$SETTINGS" "$SETTINGS.bak-statuslight"

python3 -I - "$SETTINGS" "${1:-}" <<'PY'
import json, sys

path, mode = sys.argv[1], sys.argv[2]
with open(path) as f:
    s = json.load(f)   # stops here, untouched, if settings.json is broken

ours = lambda cmd: "status-light" in cmd

# Remove our hooks, keep everyone else's.
hooks = s.get("hooks", {})
for event in list(hooks):
    groups = []
    for g in hooks[event]:
        g["hooks"] = [h for h in g.get("hooks", []) if not ours(h.get("command", ""))]
        if g["hooks"]:
            groups.append(g)
    if groups:
        hooks[event] = groups
    else:
        del hooks[event]
if ours(s.get("statusLine", {}).get("command", "")):
    del s["statusLine"]
s.get("env", {}).pop("CLAUDE_CODE_DISABLE_TERMINAL_TITLE", None)

if mode != "--uninstall":
    run = "~/.claude/status-light/status-light.sh"
    for event, state in [("SessionStart", "idle"), ("UserPromptSubmit", "busy"),
                         ("PreToolUse", "busy"), ("PostToolUse", "busy"),
                         ("SubagentStart", "busy"), ("Stop", "idle"), ("StopFailure", "idle"),
                         ("Notification", "idle"), ("SessionEnd", "off")]:
        group = {"hooks": [{"type": "command", "command": f"{run} {state}", "timeout": 10}]}
        if event == "SessionStart":
            group["matcher"] = "startup|resume|clear"   # not "compact": Claude is still working
        hooks.setdefault(event, []).append(group)
    s.setdefault("env", {})["CLAUDE_CODE_DISABLE_TERMINAL_TITLE"] = "1"   # keep our titles
    if "statusLine" in s:
        print("You already have a status line, so it was left as is.")
    else:
        s["statusLine"] = {"type": "command", "refreshInterval": 15,
                           "command": "python3 -I ~/.claude/status-light/statusline.py"}

if hooks:
    s["hooks"] = hooks
else:
    s.pop("hooks", None)
with open(path, "w") as f:
    json.dump(s, f, indent=2)
PY

if [ "${1:-}" = "--uninstall" ]; then
  echo "Removed. Restart Claude Code windows. You can now delete $DIR."
else
  echo "Installed. Restart Claude Code windows (claude --continue keeps your conversation)."
  echo "If macOS asks 'Terminal wants to control Terminal', click Allow."
fi
