# Claude Code status light

Run several Claude Code windows and see at a glance which ones need you.
For **macOS Terminal**.

- **Red** window: Claude is working.
- **Your project's colour**: Claude is waiting for you. Up to 10 projects each get their own
  (green, blue, purple, amber, teal, magenta, sky, olive, indigo, grey).
- **Window title**: `🔴 WORKING` or `🟢 YOUR TURN`, the project, and what the session is about.
- **Bottom line**: your live plan usage.

```
Session ▰▰▰▰▰▰▱▱▱▱ 57% · resets 12:10am │ Week 45% │ Context 12%
```

| | Meaning |
|---|---|
| Session | Your 5-hour usage limit (same in every window) |
| Week | Your 7-day usage limit (same in every window) |
| Context | How full this window's conversation is |

Green under 50%, amber from 50%, red from 80%.

It costs nothing: no tokens, no extra API calls.

## Install

```bash
git clone https://github.com/Cohdit/claude-status.git ~/.claude/status-light
bash ~/.claude/status-light/install.sh
```

Restart your Claude Code windows (`claude --continue` keeps your conversation).
If macOS asks *"Terminal wants to control Terminal"*, click **Allow**.

**Update:** `cd ~/.claude/status-light && git pull`
**Uninstall:** `bash ~/.claude/status-light/install.sh --uninstall`

## Customise

- **Name a session:** type `/rename My task` in Claude Code.
- **Change a project's colour:** edit `projects.conf` (for example `my-app BLUE`).
  It's created for you, stays on your computer and is never uploaded.
- **Same colours on another Mac:** copy `projects.conf` across.

## How it works

Claude Code runs `status-light.sh` at key moments (you send a message, a tool runs, Claude
stops or needs you). The script recolours that Terminal tab and sets its title. The session
name comes from Claude Code's own session title. When you quit Claude, the tab gets its
normal colours back.

`statusline.py` shows the usage numbers Claude Code already provides. Each window only
hears about usage when it gets a reply, so windows share the newest numbers and refresh
every 15 seconds.

## Licence

MIT
