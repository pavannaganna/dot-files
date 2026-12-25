#!/bin/sh
# System stats for the tmux status bar (macOS). ASCII text; non-ASCII only for the emoji markers, host icon and net arrows.
# Usage: stats.sh cpu|mem|net|icon
# cpu/mem are colored by usage: <60 green, 60-84 yellow + warning, >=85 red + high.

level() {
  # $1 label, $2 percent -> tmux-styled text
  if   [ "$2" -ge 85 ]; then printf '#[fg=colour1,bold]%s %s%% \360\237\224\245#[default]\n' "$1" "$2"
  elif [ "$2" -ge 60 ]; then printf '#[fg=colour3]%s %s%% \360\237\237\241#[default]\n' "$1" "$2"
  else                       printf '#[fg=colour2]%s %s%%#[default]\n' "$1" "$2"
  fi
}

case "$1" in
icon)
  # Mac with a battery -> laptop; Mac without (mini/iMac/Studio) -> desktop;
  # anything else -> server. Linux laptops are detected by a BAT* supply.
  if [ "$(uname)" = Darwin ]; then
    if pmset -g batt | grep -q InternalBattery; then echo "💻"; else echo "🖥️"; fi
  elif ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
    echo "💻"
  else
    echo "🗄️"
  fi
  ;;
cpu)
  # 1-second sample; idle is the 3rd column of the last line.
  idle=$(iostat -c 2 -w 1 -n 0 | tail -1 | awk '{print $3}')
  level cpu $((100 - idle))
  ;;
mem)
  # Used = app (anonymous - purgeable) + wired + compressed, like Activity Monitor.
  total=$(sysctl -n hw.memsize)
  pct=$(vm_stat | awk -v total="$total" '
    /page size of/            { ps = $8 }
    /^Anonymous pages/        { anon = $3 }
    /^Pages purgeable/        { purg = $3 }
    /^Pages wired down/       { wired = $4 }
    /occupied by compressor/  { comp = $5 }
    END {
      printf "%d\n", (anon - purg + wired + comp) * ps * 100 / total
    }')
  level mem "$pct"
  ;;
net)
  # Down/up rate on the default interface since the previous call.
  iface=$(route -n get default 2>/dev/null | awk '/interface:/ {print $2}')
  [ -z "$iface" ] && { echo "#[fg=colour245]net offline#[default]"; exit 0; }
  set -- $(netstat -ibn -I "$iface" | awk 'NR == 2 {print $7, $10}')
  rx=$1 tx=$2 now=$(date +%s)
  state="${TMPDIR:-/tmp}/tmux-net-$iface"
  [ -f "$state" ] && read prx ptx pt last < "$state"
  dt=$((now - ${pt:-now}))
  # Same second as last call: reuse the previous line instead of flickering.
  if [ "$dt" -eq 0 ] && [ -n "$last" ]; then
    echo "$last" | sed 's/_/ /g'; exit 0
  fi
  fmt() {
    awk -v b="$1" 'BEGIN {
      if (b >= 1048576) printf "%.1fM", b / 1048576
      else              printf "%.0fK", b / 1024 }'
  }
  if [ "$dt" -le 0 ] || [ "$rx" -lt "${prx:-0}" ]; then
    line="#[fg=colour245]net --#[default]"
  else
    line="#[fg=colour6]net ⬇ $(fmt $(( (rx - prx) / dt ))) ⬆ $(fmt $(( (tx - ptx) / dt )))#[default]"
  fi
  echo "$rx $tx $now $(echo "$line" | sed 's/ /_/g')" > "$state"
  echo "$line"
  ;;
esac
