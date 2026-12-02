#!/bin/bash
# Claude Code status light for macOS Terminal.app.
#   busy -> RUNNING colour (red) in every window   title "🔴 WORKING — <folder> [COLOUR]"
#   idle -> the project folder's own colour         title "🟢 YOUR TURN — <folder> [COLOUR]"
#   off  -> restore the window's original colours
# The title also shows the session's title, as kept by Claude Code (your /rename name,
# or its automatic title). Set STATUS_LIGHT_LABELS=0 to turn this off.
# Palette lives in colours.conf; project -> colour in projects.conf (private).
# Usage: status-light.sh <busy|idle|off> [ttysNNN]   (tty only for manual use)
#        status-light.sh relabel ttysNNN <transcript.jsonl>   (label a window from its session now)
# Never blocks Claude: always exits 0.

state="$1"; target="$2"; transcript_arg="$3"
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
labelf="$dir/$tname.label"; modef="$dir/$tname.mode"; transf="$dir/$tname.transcript"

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
clean_label() { LC_ALL=C tr -cd 'A-Za-z0-9 &+/.,:()-' | tr -s ' ' | sed 's/^ //; s/ $//' | cut -c1-50; }

show_title() {  # $1 busy|idle, $2 colour name
  local label=""; [ -s "$labelf" ] && label=" · $(clean_label < "$labelf")"
  if [ "$1" = busy ]; then set_title "🔴 WORKING — $project$label  [$2]"
  else set_title "🟢 YOUR TURN — $project$label  [$2]"; fi
}

# Session label = the title Claude Code itself keeps for the session: your own name
# from /rename if you set one, otherwise its automatic title (which describes the
# session as a whole, not the latest message). Read from the transcript: no tokens.
session_label() {
  local tp="$1"
  if [ -z "$tp" ]; then
    tp=$(printf '%s' "$hook_json" | python3 -I -c 'import json,sys
try: print(json.load(sys.stdin).get("transcript_path",""))
except Exception: pass' 2>/dev/null)
  fi
  [ -n "$tp" ] && printf '%s\n' "$tp" > "$transf"
  [ -n "$tp" ] || tp=$(cat "$transf" 2>/dev/null)
  [ -f "$tp" ] || return 0
  local t
  t=$(grep -a '"type":"custom-title"' "$tp" 2>/dev/null | tail -1 | sed -n 's/.*"customTitle":"\([^"]*\)".*/\1/p')
  [ -n "$t" ] || t=$(grep -a '"type":"ai-title"' "$tp" 2>/dev/null | tail -1 | sed -n 's/.*"aiTitle":"\([^"]*\)".*/\1/p')
  t=$(printf '%s' "$t" | clean_label)
  [ -n "$t" ] && printf '%s\n' "$t" > "$labelf"
  return 0
}

WHITE="{65535, 65535, 65535}"
case "$state" in
  busy|idle)
    # Already showing this state (e.g. busy after every tool step): nothing to do.
    if [ "$(cat "$modef" 2>/dev/null)" = "$state" ] && [ -s "$livef" ] && [ -s "$orig" ]; then
      [ "${STATUS_LIGHT_LABELS:-1}" = 1 ] || exit 0
      old=$(cat "$labelf" 2>/dev/null); session_label
      [ "$(cat "$labelf" 2>/dev/null)" = "$old" ] || show_title "$state" "$(cat "$livef")"
      exit 0
    fi
    save_original; c=$(pick_colour)
    echo "$state" > "$modef"
    [ "${STATUS_LIGHT_LABELS:-1}" = 1 ] && session_label
    if [ "$state" = busy ]; then paint "$(to_as "$(hex_of RUNNING)")" "$WHITE"
    else paint "$(to_as "$(hex_of "$c")")" "$WHITE"; fi
    show_title "$state" "$c" ;;
  relabel)
    [ -f "$transcript_arg" ] || { echo "usage: status-light.sh relabel ttysNNN <transcript.jsonl>" >&2; exit 1; }
    save_original; c=$(pick_colour)
    [ -s "$modef" ] || echo idle > "$modef"
    session_label "$transcript_arg"
    show_title "$(cat "$modef")" "$c" ;;
  off)
    if [ -s "$orig" ]; then
      txt=$(cat "$origtext" 2>/dev/null); valid_rgb "$txt" || txt="$WHITE"
      paint "$(cat "$orig")" "$txt"
    fi
    rm -f "$orig" "$origtext" "$livef" "$labelf" "$modef" "$transf"
    set_title "$project" ;;
esac
wait
exit 0
