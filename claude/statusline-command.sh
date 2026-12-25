#!/bin/bash

# Read JSON input from stdin
input=$(cat)

# --- Bira-style prompt line ---
RESET=$'\033[0m'
BOLD=$'\033[1m'
BOLD_GREEN=$'\033[1;32m'
BOLD_BLUE=$'\033[1;34m'
BOLD_YELLOW=$'\033[1;33m'

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
[ -z "$cwd" ] && cwd="$(pwd)"

# Shorten home directory to ~
home_dir="$HOME"
short_cwd="${cwd/#$home_dir/~}"

# Get git branch (skip optional locks)
git_branch=""
if git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
  git_branch=$(git -C "$cwd" -c core.checkStat=minimum symbolic-ref --short HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
fi

# Build the bira-style top line
printf "╭─"
printf "%s%s%s@%s%s " "$BOLD_GREEN" "$(whoami)" "$RESET" "$(hostname -s)" "$RESET"
printf "%s%s%s%s " "$BOLD" "$BOLD_BLUE" "$short_cwd" "$RESET"
if [ -n "$git_branch" ]; then
  printf "%s‹%s›%s " "$BOLD_YELLOW" "$git_branch" "$RESET"
fi
printf "\n"
printf "╰─ "

# Extract token usage data
total_input=$(echo "$input" | jq -r '.context_window.total_input_tokens // 0')
total_output=$(echo "$input" | jq -r '.context_window.total_output_tokens // 0')
model_id=$(echo "$input" | jq -r '.model.id // empty')

# Extract pre-calculated context window percentages
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
remaining_pct=$(echo "$input" | jq -r '.context_window.remaining_percentage // empty')

# Calculate cost based on model pricing (as of Jan 2025)
# Prices are per million tokens
case "$model_id" in
  "claude-opus-4"*)
    input_price=15.00
    output_price=75.00
    ;;
  "claude-sonnet-4"*)
    input_price=3.00
    output_price=15.00
    ;;
  "claude-3-5-sonnet"*)
    input_price=3.00
    output_price=15.00
    ;;
  "claude-3-5-haiku"*)
    input_price=0.80
    output_price=4.00
    ;;
  "claude-haiku-4"*)
    input_price=0.25
    output_price=1.25
    ;;
  *)
    input_price=3.00
    output_price=15.00
    ;;
esac

# Calculate total cost in dollars
input_cost=$(echo "scale=4; $total_input * $input_price / 1000000" | bc)
output_cost=$(echo "scale=4; $total_output * $output_price / 1000000" | bc)
total_cost=$(echo "scale=4; $input_cost + $output_cost" | bc)

# --- Total cost spent today, across all sessions ---
# Claude Code provides the current session's cumulative spend in .cost.total_cost_usd.
# We persist the latest cumulative cost per session, keyed by date, then sum today's.
session_id=$(echo "$input" | jq -r '.session_id // empty')
session_cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
# Fall back to the token-derived estimate if no authoritative session cost is present
[ -z "$session_cost" ] && session_cost="$total_cost"
[ -z "$session_cost" ] && session_cost=0
# Normalize bc's leading-dot output (e.g. ".2359" -> "0.2359") so it is valid JSON
case "$session_cost" in .*) session_cost="0$session_cost";; esac

daily_cost="$session_cost"
state_file="$HOME/.claude/statusline-daily-cost.json"
today=$(date +%Y-%m-%d)
if [ -n "$session_id" ]; then
  new_state=$(jq -c -n \
      --arg sid "$session_id" \
      --argjson cost "$session_cost" \
      --arg today "$today" \
      --slurpfile prev <(cat "$state_file" 2>/dev/null) '
        ($prev[0] // {date:"", sessions:{}}) as $p
        | (if $p.date == $today then ($p.sessions // {}) else {} end) as $s
        | {date: $today, sessions: ($s + {($sid): $cost})}
      ' 2>/dev/null)
  if [ -n "$new_state" ]; then
    tmp="$state_file.tmp.$$"
    printf '%s' "$new_state" > "$tmp" 2>/dev/null && mv -f "$tmp" "$state_file" 2>/dev/null
    daily_cost=$(printf '%s' "$new_state" | jq -r '.sessions | add // 0' 2>/dev/null)
  fi
fi
daily_cost_fmt=$(printf "%.2f" "$daily_cost" 2>/dev/null || echo "$daily_cost")

# Format token counts with commas
format_number() {
  printf "%'d" "$1" 2>/dev/null || printf "%d" "$1"
}

total_input_fmt=$(format_number "$total_input")
total_output_fmt=$(format_number "$total_output")

# ANSI escape codes using $'...' syntax so they expand correctly as variables
RESET=$'\033[0m'
BOLD_CYAN=$'\033[1;36m'
DIM=$'\033[2m'
BRIGHT_WHITE=$'\033[1;97m'
BRIGHT_GREEN=$'\033[1;32m'
BRIGHT_YELLOW=$'\033[1;93m'
BOLD_YELLOW=$'\033[1;33m'
BOLD_MAGENTA=$'\033[1;35m'
COLOR_GREEN=$'\033[0;32m'
COLOR_YELLOW=$'\033[0;33m'
COLOR_RED=$'\033[0;31m'

# Pick a color for a rate-limit usage %: green <50, yellow 50-74, red >=75
limit_color_for() {
  local pi
  pi=$(printf "%.0f" "$1" 2>/dev/null || echo 0)
  if [ "$pi" -ge 75 ]; then printf '%s' "$COLOR_RED"
  elif [ "$pi" -ge 50 ]; then printf '%s' "$COLOR_YELLOW"
  else printf '%s' "$COLOR_GREEN"; fi
}

# Claude Code rate-limit usage (Pro/Max only; present after the first API response)
limit_5h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
limit_7d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Choose context color based on usage: green -> yellow -> red
context_color="$COLOR_GREEN"
if [ -n "$used_pct" ]; then
  used_int=$(printf "%.0f" "$used_pct" 2>/dev/null || echo 0)
  if [ "$used_int" -ge 75 ]; then
    context_color="$COLOR_RED"
  elif [ "$used_int" -ge 50 ]; then
    context_color="$COLOR_YELLOW"
  fi
fi

# Build the status line
printf "%sTokens:%s " "$BOLD_CYAN" "$RESET"
printf "%s↑%s ↓%s%s  " "$BRIGHT_WHITE" "$total_input_fmt" "$total_output_fmt" "$RESET"
printf "%sCost:%s " "$BOLD_YELLOW" "$RESET"
printf "%s\$%s%s  " "$BRIGHT_GREEN" "$total_cost" "$RESET"
printf "%sToday:%s " "$BOLD_YELLOW" "$RESET"
printf "%s\$%s%s  " "$BRIGHT_YELLOW" "$daily_cost_fmt" "$RESET"

# Rate-limit usage segment (shown only when Claude Code provides it)
if [ -n "$limit_5h" ] || [ -n "$limit_7d" ]; then
  printf "%sLimits:%s " "$BOLD_CYAN" "$RESET"
  if [ -n "$limit_5h" ]; then
    lc=$(limit_color_for "$limit_5h")
    lp=$(printf "%.0f" "$limit_5h" 2>/dev/null || echo "$limit_5h")
    printf "%s5h%s %s%s%%%s  " "$DIM" "$RESET" "$lc" "$lp" "$RESET"
  fi
  if [ -n "$limit_7d" ]; then
    lc=$(limit_color_for "$limit_7d")
    lp=$(printf "%.0f" "$limit_7d" 2>/dev/null || echo "$limit_7d")
    printf "%s7d%s %s%s%%%s  " "$DIM" "$RESET" "$lc" "$lp" "$RESET"
  fi
fi

# Model name
model_display=$(echo "$input" | jq -r '.model.display_name // empty')
if [ -n "$model_display" ]; then
  BOLD_WHITE=$'\033[1;37m'
  printf "%sModel:%s %s%s%s  " "$BOLD_CYAN" "$RESET" "$BOLD_WHITE" "$model_display" "$RESET"
fi

# Context progress bar
if [ -n "$used_pct" ]; then
  used_int=$(printf "%.0f" "$used_pct" 2>/dev/null || echo 0)
  bar_width=20
  filled=$(( used_int * bar_width / 100 ))
  [ "$filled" -gt "$bar_width" ] && filled=$bar_width
  empty=$(( bar_width - filled ))

  bar=""
  i=0
  while [ $i -lt $filled ]; do bar="${bar}█"; i=$(( i + 1 )); done
  i=0
  while [ $i -lt $empty ]; do bar="${bar}░"; i=$(( i + 1 )); done

  used_rounded=$(printf "%.0f" "$used_pct" 2>/dev/null || echo "$used_pct")
  printf "%sContext:%s " "$BOLD_MAGENTA" "$RESET"
  printf "%s[%s%s%s]%s %s%s%%%s" "$DIM" "$RESET" "$context_color" "$bar" "$DIM" "$RESET" "$context_color" "$used_rounded" "$RESET"
fi

echo
