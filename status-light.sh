#!/bin/bash
# Claude Code status light for macOS Terminal. Run by Claude Code hooks:
#   status-light.sh busy  -> dark red background     (Claude is working)
#   status-light.sh idle  -> the project's colour    (Claude needs you)
#   status-light.sh off   -> original colours back   (session ended)
# It never blocks Claude: every path exits 0.

umask 077
state=$1
here=$(cd "$(dirname "$0")" && pwd)
dir=$here/.state
projects=$here/projects.conf
mkdir -p "$dir"; touch "$projects"

# Colours as Terminal RGB (0-65535). All very dark, so white text stays readable.
RED="19018 0 0"
NAMES=(GREEN BLUE PURPLE AMBER TEAL MAGENTA SKY OLIVE INDIGO GREY)
rgb() {
  case $1 in
    GREEN) echo "0 10794 3598" ;;      BLUE) echo "0 8224 23130" ;;
    PURPLE) echo "14392 0 24672" ;;    AMBER) echo "14906 9766 0" ;;
    TEAL) echo "0 12336 14392" ;;      MAGENTA) echo "19018 0 16448" ;;
    SKY) echo "0 10280 19018" ;;       OLIVE) echo "9766 11822 0" ;;
    INDIGO) echo "7196 4112 32896" ;;  GREY) echo "9766 9766 9766" ;;
  esac
}

# The hook's JSON input: the session transcript (for its title) and, when Claude
# stops, any helpers (subagents, workflows) still running: they report back and
# wake Claude, so that's still working. Shells and monitors don't count: a dev
# server can run for hours with nothing happening.
input=""; [ -t 0 ] || input=$(cat)
transcript=$(grep -o -m1 '"transcript_path": *"[^"]*"' <<< "$input" | sed 's/.*: *"//; s/"$//')
background=""
grep -qE '"type": *"(subagent|workflow)"' <<< "$input" && background=" (helpers running)"

# Hooks have no terminal of their own: walk up to the Claude process that does.
tty="" pid=$$
while [ "${pid:-0}" -gt 1 ]; do
  read -r t ppid < <(ps -o tty=,ppid= -p "$pid" 2>/dev/null)
  if [[ $t =~ ^ttys[0-9]+$ ]]; then tty=$t; break; fi
  pid=$ppid
done
[ -n "$tty" ] || exit 0
f=$dir/$tty

# Keep only safe characters: these strings end up in the window title.
safe() { LC_ALL=C tr -cd 'A-Za-z0-9 ._:&+/()-' | tr -s ' ' | cut -c1-50; }
project=$(basename "$PWD" | safe | tr ' ' '_')
project=${project:-project}

# Colour this tab ("r g b" background), or with "profile" put back the colours of
# the tab's own Terminal profile. Nothing to remember, nothing to go stale.
# Fails when no tab has this terminal.
paint() {
  [ "$(osascript - "/dev/$tty" "$1" <<'EOF' 2>/dev/null
on run {ttyPath, bg}
  tell application "Terminal"
    repeat with w in windows
      repeat with t in tabs of w
        if tty of t is ttyPath then
          if bg is "profile" then
            set p to settings set (name of current settings of t)
            set background color of t to background color of p
            set normal text color of t to normal text color of p
            set bold text color of t to bold text color of p
          else
            set c to words of bg
            set background color of t to {(item 1 of c) as integer, (item 2 of c) as integer, (item 3 of c) as integer}
            set normal text color of t to {65535, 65535, 65535}
            set bold text color of t to {65535, 65535, 65535}
          end if
          return "ok"
        end if
      end repeat
    end repeat
  end tell
end run
EOF
  )" = ok ]
}

# The same, sent down the terminal as escape codes, the way the title goes. A
# background session has no tab of its own: the window you see only shows it,
# and passes these on. Terminal shows a colour sent this way darker, so each
# value is lifted first to land on the same shade.
escape() {
  if [ "$1" = profile ]; then printf '\033]110\007\033]111\007'
  else printf '\033]11;rgb:%04x/%04x/%04x\007\033]10;rgb:ffff/ffff/ffff\007' \
    $(awk '{ for (i = 1; i <= 3; i++) print int(65535 * ($i / 65535) ^ 0.82) }' <<< "$1")
  fi > "/dev/$tty" 2>/dev/null
}

set_title() { printf '\033]0;%s\007' "$1" > "/dev/$tty" 2>/dev/null; }

if [ "$state" = off ]; then
  paint profile || escape profile
  set_title "$project"
  rm -f "$f".*
  exit 0
fi
[ "$state" = busy ] || [ "$state" = idle ] || exit 0

# This window's colour: the project's saved colour, or a free one for a new project.
# A second window on the same project borrows a free colour for that session.
pick_colour() {
  local used=" " g other c n
  for g in "$dir"/ttys*.colour; do
    [ -e "$g" ] || continue
    other=$(basename "$g" .colour)
    [ "$other" = "$tty" ] && continue
    if ps -t "$other" -o comm= 2>/dev/null | grep -q claude; then used+="$(cat "$g") "
    else rm -f "$dir/$other".*; fi
  done
  c=$(awk -v p="$project" '$1 == p { print $2; exit }' "$projects")
  if [ -z "$c" ]; then
    local taken=" $(awk '!/^#/ { print $2 }' "$projects" | tr '\n' ' ') "
    for n in "${NAMES[@]}"; do [[ $taken == *" $n "* ]] || { c=$n; break; }; done
    # All 10 taken: cycle through them again (open windows still never share one).
    c=${c:-${NAMES[$(( $(grep -vc '^#' "$projects") % ${#NAMES[@]} ))]}}
    echo "$project $c" >> "$projects"
  fi
  if [[ $used == *" $c "* ]]; then
    for n in "${NAMES[@]}"; do [[ $used == *" $n "* ]] || { c=$n; break; }; done
  fi
  echo "$c"
}
colour=$(cat "$f.colour" 2>/dev/null)
[ -n "$(rgb "$colour")" ] || { colour=$(pick_colour); echo "$colour" > "$f.colour"; }

# What the session is about: your /rename name, else Claude Code's own title. No tokens.
label=""
if [ -f "$transcript" ]; then
  label=$(grep -a '"type":"custom-title"' "$transcript" | tail -1 | sed -n 's/.*"customTitle":"\([^"]*\)".*/\1/p' | safe)
  [ -n "$label" ] || label=$(grep -a '"type":"ai-title"' "$transcript" | tail -1 | sed -n 's/.*"aiTitle":"\([^"]*\)".*/\1/p' | safe)
fi
[ -n "$label" ] && label=" · $label"

# Stopped, but helpers will wake Claude again: that's still working.
[ -n "$background" ] && state=busy

show() {  # $1 background colour, $2 title
  set_title "$2"   # always: cheap, and something else may have changed it
  if [ ! -e "$f.remote" ]; then
    [ "$(cat "$f.bg" 2>/dev/null)" = "$1" ] && return   # recolour only on a change
    echo "$1" > "$f.bg"
    paint "$1" && return
    touch "$f.remote"   # no tab of its own: from now on, skip the search
  fi
  escape "$1"   # every time: cheap, and the window showing it can change
}

if [ "$state" = busy ]; then
  rm -f "$f.wait"   # cancel any "your turn" that hasn't shown yet
  show "$RED" "🔴 WORKING — $project$label$background  [$colour]"
  exit 0
fi

# Your turn, but only if Claude is still stopped 3 seconds from now. Claude often
# carries on straight away (another plugin's hook, a queued step), and a flash of
# colour would pull your attention for nothing.
echo $$ > "$f.wait"
(
  sleep 3
  [ "$(cat "$f.wait" 2>/dev/null)" = "$$" ] || exit 0
  rm -f "$f.wait"
  show "$(rgb "$colour")" "🟢 YOUR TURN — $project$label  [$colour]"
) </dev/null >/dev/null 2>&1 &
exit 0
