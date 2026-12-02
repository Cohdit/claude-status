#!/bin/bash
# Installs the Claude Code status light on this Mac.
# 1. git clone https://github.com/Cohdit/claude-status.git ~/.claude/status-light   (or copy this folder there)
# 2. Run:  bash ~/.claude/status-light/install.sh
# 3. Restart your Claude Code windows (claude --continue keeps the conversation).
set -e
DIR="$HOME/.claude/status-light"
[ -f "$DIR/status-light.sh" ] || { echo "Put this folder at $DIR first."; exit 1; }
chmod +x "$DIR/status-light.sh" "$DIR/statusline.sh"
mkdir -p "$DIR/.state"
chmod 700 "$DIR/.state"; [ -f "$DIR/projects.conf" ] && chmod 600 "$DIR/projects.conf"
S="$HOME/.claude/settings.json"
if [ -f "$S" ]; then
  # Keep the very first backup (the pre-install settings); never overwrite it.
  [ -f "$S.bak-statuslight" ] || cp "$S" "$S.bak-statuslight"
  python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$S" || { echo "settings.json is not valid JSON; not touching it."; exit 1; }
else
  echo '{}' > "$S"
fi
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
# Usage status line, unless you already use a different one.
sl = s.get("statusLine") or {}
if not sl or "status-light" in sl.get("command", ""):
    s["statusLine"] = {"type": "command", "command": "~/.claude/status-light/statusline.sh", "refreshInterval": 15}
else:
    print("Kept your existing statusLine; to use the usage line set it to ~/.claude/status-light/statusline.sh")
json.dump(s, open(p, "w"), indent=2)
PY
echo "Status light installed. Restart your Claude Code windows."
echo "If macOS asks 'Terminal wants to control Terminal', click Allow."
