# Plain-ASCII oh-my-zsh theme matching the tmux status bar colors.
#   green  (2)   session / ok      blue (4)   current dir
#   yellow (3)   uncommitted       red  (1)   last command failed
#   gray (245)   secondary text
#
#   [2026-12-24 22:10:05] ~/dot-files git:(master *)
#   >                                     [icon] user@host
#
# The timestamp is refreshed when Enter is pressed, so in scrollback it shows
# when each command started, not when the prompt was first drawn.

ZSH_THEME_GIT_PROMPT_PREFIX="%F{245}git:(%F{2}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%F{245})%f"
ZSH_THEME_GIT_PROMPT_DIRTY=" %F{3}*"
ZSH_THEME_GIT_PROMPT_CLEAN=""

PROMPT='%F{245}[%D{%Y-%m-%d %H:%M:%S}]%f %F{4}%B%~%b%f $(git_prompt_info)
%(?.%F{2}.%F{1})>%f '
# Host icon: Mac with battery -> laptop, other Mac -> desktop, else server.
if [[ $OSTYPE == darwin* ]]; then
  pmset -g batt 2>/dev/null | grep -q InternalBattery && _tm_icon='💻' || _tm_icon='🖥️'
elif ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
  _tm_icon='💻'
else
  _tm_icon='🗄️'
fi

# Right side: exit code of a failed command (red), then icon user@host (gray).
RPROMPT='%(?..%F{1}[%?]%f )%{${_tm_icon}%2G%} %F{245}%n@%m%f'

# Redraw the prompt (and its timestamp) at the moment a command is submitted.
_tm_accept_line() {
  zle reset-prompt
  zle .accept-line
}
zle -N accept-line _tm_accept_line
