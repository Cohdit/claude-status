#!/bin/bash
# Claude Code status light for macOS Terminal.app.
#   busy -> RUNNING colour (red) in every window   title "🔴 WORKING — <folder> [COLOUR]"
#   idle -> the project folder's own colour         title "🟢 YOUR TURN — <folder> [COLOUR]"
#   off  -> restore the window's original colours
# Palette lives in colours.conf; project -> colour in projects.conf (private).
# Usage: status-light.sh <busy|idle|off> [ttysNNN]   (tty only for manual use)
# Never blocks Claude: always exits 0.

state="$1"; target="$2"
umask 077   # state and project files are private to this user
[ -t 0 ] || cat >/dev/null 2>&1   # drain hook JSON from stdin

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

WHITE="{65535, 65535, 65535}"
case "$state" in
  busy|idle)
    save_original; c=$(pick_colour)
    if [ "$state" = busy ]; then
      paint "$(to_as "$(hex_of RUNNING)")" "$WHITE"; set_title "🔴 WORKING — $project  [$c]"
    else
      paint "$(to_as "$(hex_of "$c")")" "$WHITE"; set_title "🟢 YOUR TURN — $project  [$c]"
    fi ;;
  off)
    if [ -s "$orig" ]; then
      txt=$(cat "$origtext" 2>/dev/null); valid_rgb "$txt" || txt="$WHITE"
      paint "$(cat "$orig")" "$txt"
    fi
    rm -f "$orig" "$origtext" "$livef"
    set_title "$project" ;;
esac
wait
exit 0
