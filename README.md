# Claude Code status light

See at a glance which Claude Code windows are busy and which need you.
Built for the macOS **Terminal.app**.

- **Dark red** background: Claude is working.
- **Your project's own colour** (green, blue, purple, amber or teal): Claude is waiting for you.
- The window title says `🔴 WORKING` or `🟢 YOUR TURN`, the project folder, what the session is
  about (for example `Claude Code terminal status indicator`) and the window's colour.
- Text is set to white, and every background is dark enough that Claude's grey text stays readable.

## Install

```bash
git clone https://github.com/Cohdit/claude-status.git ~/.claude/status-light
bash ~/.claude/status-light/install.sh
```

Then restart your Claude Code windows (`claude --continue` reopens the last conversation).
If macOS asks "Terminal wants to control Terminal", click **Allow**.

## Update

```bash
cd ~/.claude/status-light && git pull
```

## Choose colours

- `colours.conf` sets the palette: `colour NAME HEX`. `RUNNING` is the busy colour shown in every window.
- `projects.conf` gives each project folder its colour: `folder <project-folder> <COLOUR>`.
  It is created automatically (new projects get the first unused colour) and is **not**
  committed, so your project names stay private. Copy it between machines to keep the
  same colours everywhere.

Keep backgrounds very dark so the text stays readable.

## Session labels

The title shows what the session is about, using the title Claude Code itself keeps for each
session. It is read from the session's transcript, so it costs **no tokens**.

- Name a session yourself with `/rename <name>` in Claude Code. Your name always wins.
- Otherwise Claude Code's automatic session title is used.

To label a window straight away from its conversation file:

```bash
~/.claude/status-light/status-light.sh relabel ttys003 ~/.claude/projects/<project>/<session-id>.jsonl
```

To turn labels off, add `"STATUS_LIGHT_LABELS": "0"` under `env` in `~/.claude/settings.json`.

## Usage line

The bottom of each Claude Code window shows your live plan usage in one line:

```
Session ▰▰▰▰▰▰▱▱▱▱ 57% · resets 12:10am │ Week 45% │ Context 12%
```

- **Session**: the current 5-hour usage limit (the "Current session" bar on claude.ai), and when it resets.
- **Week**: the 7-day limit.
- **Context**: how full this conversation's context window is.

Green under 50%, amber from 50%, red from 80%. The numbers come from Claude Code itself,
so the line makes no API calls and uses no tokens.

Each window only hears about usage when it gets a reply, so an idle window would fall behind.
All windows therefore share the newest numbers through `.state/usage.json`, and each line
refreshes every 15 seconds (`refreshInterval` in the `statusLine` setting).

## How it works

Claude Code [hooks](https://docs.claude.com/en/docs/claude-code/hooks) run `status-light.sh`
when a session starts, when you send a prompt, after each tool runs, when Claude stops or
needs your input, and when the session ends. The script finds the Terminal tab that the
session runs in and recolours it with AppleScript. When you exit Claude, the tab's
original colours come back.

## Uninstall

Remove the `status-light` entries from `hooks` in `~/.claude/settings.json`
(the installer saves a backup as `settings.json.bak-statuslight`), then delete this folder.
