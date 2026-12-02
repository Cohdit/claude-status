#!/bin/bash
# Claude Code status light for macOS Terminal.app.
#   busy -> RUNNING colour (red) in every window   title "🔴 WORKING — <folder> [COLOUR]"
#   idle -> the project folder's own colour         title "🟢 YOUR TURN — <folder> [COLOUR]"
#   off  -> restore the window's original colours
# The title also shows a 2-5 word summary of the current task, written in the
# background by Claude Haiku from your latest prompt (set STATUS_LIGHT_LABELS=0 to turn off).
# Palette lives in colours.conf; project -> colour in projects.conf (private).
# Usage: status-light.sh <busy|idle|off> [ttysNNN]   (tty only for manual use)
# Never blocks Claude: always exits 0.

state="$1"; target="$2"
umask 077   # state and project files are private to this user
[ "${STATUS_LIGHT_SKIP:-0}" = 1 ] && exit 0   # the background summary call must not repaint anything
hook_json=""; [ -t 0 ] || hook_json=$(cat 2>/dev/null)

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
conf="$here/colours.conf"
projects="$here/projects.conf"; [ -f "$projects" ] || : > "$projects"
dir="$here/.state"; mkdir -p "$dir"

# Find this session's terminal (hooks have no tty; walk up to the claude process).
tty=""
if [ -n "$target" ]; then
  target="${target#/dev/}"
  [[ "$target" =~ ^ttys[0-9]+$ ]] || exit 0
  tty="/dev/$target"
else
  pid=$$
  while [ "${pid:-1}" -gt 1 ]; do
    t=$(ps -o tty= -p "$pid" 2>/dev/null | tr -d ' ')
    if [[ "$t" =~ ^ttys[0-9]+$ ]]; then tty="/dev/$t"; break; fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
  done
fi
[ -z "$tty" ] && exit 0
tname=$(basename "$tty")
# Folder name goes into the window title and projects.conf: allow only safe printable characters.
project=$(basename "$PWD" | LC_ALL=C tr -cd 'A-Za-z0-9._ -' | cut -c1-60)
[ -n "$project" ] || project="project"
project=${project// /_}

orig="$dir/$tname.bg"; origtext="$dir/$tname.text"; livef="$dir/$tname.colour"
labelf="$dir/$tname.label"; modef="$dir/$tname.mode"

hex_of()  { awk -v n="$1" '$1=="colour" && $2==n && $3 ~ /^[0-9A-Fa-f]{6}$/ {print $3; exit}' "$conf"; }
to_as()   { local h=$1; [[ "$h" =~ ^[0-9A-Fa-f]{6}$ ]] || h=000000; printf '{%d, %d, %d}' $((16#${h:0:2}*257)) $((16#${h:2:2}*257)) $((16#${h:4:2}*257)); }
palette() { awk '$1=="colour" && $2!="RUNNING" && $2 ~ /^[A-Z]+$/ {print $2}' "$conf"; }
saved_for() { awk -v p="$1" '$1=="folder" && $2==p && $3 ~ /^[A-Z]+$/ {print $3; exit}' "$projects"; }
# AppleScript colour literal, e.g. {6447, 7462, 10000}. Anything else is rejected, so
# nothing read from a file can ever be run as AppleScript.
valid_rgb() { [[ "$1" =~ ^\{[0-9]{1,5},\ [0-9]{1,5},\ [0-9]{1,5}\}$ ]]; }

# Colours currently shown by OTHER live Claude windows.
live_used() {
  for f in "$dir"/*.colour; do
    [ -e "$f" ] || continue
    other=$(basename "$f" .colour); [ "$other" = "$tname" ] && continue
    if ps -t "$other" -o comm= 2>/dev/null | grep -q claude; then grep -E '^[A-Z]+$' "$f"
    else rm -f "$f" "$dir/$other.bg" "$dir/$other.text"; fi
  done
}

pick_colour() {
  # Keep whatever this window already has for the rest of the session.
  if [ -s "$livef" ]; then c=$(cat "$livef"); [[ "$c" =~ ^[A-Z]+$ ]] && { echo "$c"; return; }; fi
  used=" $(live_used | tr '\n' ' ') "
  c=$(saved_for "$project")
  if [ -z "$c" ]; then
    # New project: first colour not assigned to any project, else first not live.
    assigned=" $(awk '$1=="folder"{print $3}' "$projects" | tr '\n' ' ') "
    for n in $(palette); do case "$assigned" in *" $n "*) ;; *) c=$n; break;; esac; done
    [ -z "$c" ] && for n in $(palette); do case "$used" in *" $n "*) ;; *) c=$n; break;; esac; done
    [ -z "$c" ] && c=$(palette | head -1)
    printf 'folder %-15s %s\n' "$project" "$c" >> "$projects"
  else
    # Same project open twice: borrow a free colour for the second window (not saved).
    case "$used" in *" $c "*)
      for n in $(palette); do case "$used" in *" $n "*) ;; *) c=$n; break;; esac; done;;
    esac
  fi
  echo "$c" > "$livef"; echo "$c"
}

on_tab() {
  osascript 2>/dev/null <<EOF
tell application "Terminal"
  repeat with w in windows
    repeat with t in tabs of w
      if tty of t is "$tty" then
        $1
      end if
    end repeat
  end repeat
end tell
EOF
}

save_original() {
  [ -s "$orig" ] && return
  on_tab 'set c to background color of t
        return "{" & (item 1 of c) & ", " & (item 2 of c) & ", " & (item 3 of c) & "}"' > "$orig"
  on_tab 'set c to normal text color of t
        return "{" & (item 1 of c) & ", " & (item 2 of c) & ", " & (item 3 of c) & "}"' > "$origtext"
  valid_rgb "$(cat "$orig" 2>/dev/null)" || rm -f "$orig" "$origtext"
}

paint() {  # $1 background, $2 text
  valid_rgb "$1" && valid_rgb "$2" || return 0
  on_tab "set background color of t to $1
        set normal text color of t to $2
        set bold text color of t to $2
        return" >/dev/null &
}

set_title() { printf '\033]0;%s\007' "$1" > "$tty" 2>/dev/null; }

# Only safe printable characters from the summary reach the title.
clean_label() { LC_ALL=C tr -cd 'A-Za-z0-9 &+/.,-' | tr -s ' ' | sed 's/^ //; s/ $//' | cut -c1-40; }

show_title() {  # $1 busy|idle, $2 colour name
  local label=""; [ -s "$labelf" ] && label=" · $(clean_label < "$labelf")"
  if [ "$1" = busy ]; then set_title "🔴 WORKING — $project$label  [$2]"
  else set_title "🟢 YOUR TURN — $project$label  [$2]"; fi
}

# Ask Claude Haiku for a short task label, in the background, then refresh the title.
summarise() {
  [ "${STATUS_LIGHT_LABELS:-1}" = 1 ] || return 0
  local prompt
  prompt=$(printf '%s' "$hook_json" | python3 -I -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit()
if d.get("hook_event_name") == "UserPromptSubmit":
    print(str(d.get("prompt", ""))[:1500])' 2>/dev/null)
  # Short replies ("yes", "ok go ahead") keep the current label: no call needed.
  [ ${#prompt} -ge 20 ] || return 0
  command -v claude >/dev/null 2>&1 || return 0
  local current="(none)"; [ -s "$labelf" ] && current=$(clean_label < "$labelf")
  (
    new=$(printf 'You name terminal windows so a developer can tell them apart.\nProject folder: %s\nCurrent label: %s\nThe developer just asked Claude:\n<request>\n%s\n</request>\nReply with ONLY a 2-5 word label in Title Case saying what is being achieved, e.g. "Fix Login Redirect" or "Add CSV Export". No quotes, no punctuation. If the request continues the same task, reply with the current label unchanged.' \
            "$project" "$current" "$prompt" |
          STATUS_LIGHT_SKIP=1 claude -p --model haiku --setting-sources "" --strict-mcp-config \
            --no-session-persistence --disable-slash-commands --tools "" 2>/dev/null | head -1 | clean_label)
    [ -n "$new" ] || exit 0
    [ -s "$livef" ] || exit 0          # session ended meanwhile
    printf '%s\n' "$new" > "$labelf"
    show_title "$(cat "$modef" 2>/dev/null)" "$(cat "$livef")"
  ) </dev/null >/dev/null 2>&1 &
  disown
}

WHITE="{65535, 65535, 65535}"
case "$state" in
  busy|idle)
    save_original; c=$(pick_colour)
    echo "$state" > "$modef"
    if [ "$state" = busy ]; then paint "$(to_as "$(hex_of RUNNING)")" "$WHITE"
    else paint "$(to_as "$(hex_of "$c")")" "$WHITE"; fi
    show_title "$state" "$c" ;;
  off)
    if [ -s "$orig" ]; then
      txt=$(cat "$origtext" 2>/dev/null); valid_rgb "$txt" || txt="$WHITE"
      paint "$(cat "$orig")" "$txt"
    fi
    rm -f "$orig" "$origtext" "$livef" "$labelf" "$modef"
    set_title "$project" ;;
esac
wait
[ "$state" = busy ] && summarise
exit 0
