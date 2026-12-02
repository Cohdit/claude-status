#!/bin/bash
# Installs the Claude Code status light on this Mac.
# 1. git clone https://github.com/Cohdit/claude-status.git ~/.claude/status-light   (or copy this folder there)
# 2. Run:  bash ~/.claude/status-light/install.sh
# 3. Restart your Claude Code windows (claude --continue keeps the conversation).
set -e
DIR="$HOME/.claude/status-light"
[ -f "$DIR/status-light.sh" ] || { echo "Put this folder at $DIR first."; exit 1; }
chmod +x "$DIR/status-light.sh"
mkdir -p "$DIR/.state"
S="$HOME/.claude/settings.json"
[ -f "$S" ] && cp "$S" "$S.bak-statuslight" || echo '{}' > "$S"
python3 - "$S" <<'PY'
import json, sys
p = sys.argv[1]
s = json.load(open(p))
hooks = s.setdefault("hooks", {})
# Remove any older status-light hooks, then add the current ones.
for ev in list(hooks):
    groups = []
    for g in hooks[ev]:
        g["hooks"] = [h for h in g.get("hooks", []) if "status-light" not in h.get("command", "")]
        if g["hooks"]: groups.append(g)
    if groups: hooks[ev] = groups
    else: del hooks[ev]
for ev, st in [("SessionStart","idle"),("UserPromptSubmit","busy"),("PostToolUse","busy"),
               ("Stop","idle"),("Notification","idle"),("SessionEnd","off")]:
    hooks.setdefault(ev, []).append({"hooks": [{"type": "command",
        "command": f"~/.claude/status-light/status-light.sh {st}", "timeout": 10}]})
s.setdefault("env", {})["CLAUDE_CODE_DISABLE_TERMINAL_TITLE"] = "1"
json.dump(s, open(p, "w"), indent=2)
PY
echo "Status light installed. Restart your Claude Code windows."
echo "If macOS asks 'Terminal wants to control Terminal', click Allow."
