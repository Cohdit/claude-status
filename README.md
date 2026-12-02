# Claude Code status light

See at a glance which Claude Code windows are busy and which need you.
Built for the macOS **Terminal.app**.

- **Dark red** background: Claude is working.
- **Your project's own colour** (green, blue, purple, amber or teal): Claude is waiting for you.
- The window title says `🔴 WORKING` or `🟢 YOUR TURN`, the project folder, a 2-5 word summary of
  the task (for example `Fix Login Redirect`) and the window's colour.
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

## Task labels

When you send a prompt, Claude Haiku reads your last few requests in that session and writes
a 2-5 word label in the background (a few seconds; Claude is never held up). Short replies like
"yes" keep the current label. A window with no label yet gets one on its next step.

To label a window straight away from its conversation file:

```bash
~/.claude/status-light/status-light.sh relabel ttys003 ~/.claude/projects/<project>/<session-id>.jsonl
```
This makes one small Haiku call per prompt, using your normal Claude login, with no tools,
hooks, plugins or MCP servers. To turn labels off, add `"STATUS_LIGHT_LABELS": "0"` under
`env` in `~/.claude/settings.json`.

## How it works

Claude Code [hooks](https://docs.claude.com/en/docs/claude-code/hooks) run `status-light.sh`
when a session starts, when you send a prompt, after each tool runs, when Claude stops or
needs your input, and when the session ends. The script finds the Terminal tab that the
session runs in and recolours it with AppleScript. When you exit Claude, the tab's
original colours come back.

## Uninstall

Remove the `status-light` entries from `hooks` in `~/.claude/settings.json`
(the installer saves a backup as `settings.json.bak-statuslight`), then delete this folder.
