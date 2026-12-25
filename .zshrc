export ZSH="$HOME/.oh-my-zsh"

# Theme lives in ~/dot-files/zsh; link it into oh-my-zsh on first run.
[[ -e $ZSH/custom/themes/tmux-match.zsh-theme ]] || \
  ln -s "$HOME/dot-files/zsh/tmux-match.zsh-theme" "$ZSH/custom/themes/"
ZSH_THEME="tmux-match"

plugins=(git zsh-autosuggestions)

source $ZSH/oh-my-zsh.sh

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
__conda_setup="$('/opt/anaconda3/bin/conda' 'shell.zsh' 'hook' 2> /dev/null)"
if [ $? -eq 0 ]; then
    eval "$__conda_setup"
else
    if [ -f "/opt/anaconda3/etc/profile.d/conda.sh" ]; then
        . "/opt/anaconda3/etc/profile.d/conda.sh"
    else
        export PATH="/opt/anaconda3/bin:$PATH"
    fi
fi
unset __conda_setup
# <<< conda initialize <<<

export PATH="/opt/homebrew/bin:$PATH"

# fzf setup
eval "$(fzf --zsh)"
export PYENV_ROOT="$HOME/.pyenv"
[[ -d $PYENV_ROOT/bin ]] && export PATH="$PYENV_ROOT/bin:$PATH"
eval "$(pyenv init -)"

export PATH="$HOME/.cargo/env:$PATH"
export PATH="${KREW_ROOT:-$HOME/.krew}/bin:$PATH"
. "$HOME/.cargo/env"

export PATH="$HOME/go/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"

printf '\eP$f{"hook": "SourcedRcFileForWarp", "value": { "shell": "zsh" }}\x9c'

# opencode
export PATH=$HOME/.opencode/bin:$PATH

# OpenClaw Completion
[ -f "$HOME/.openclaw/completions/openclaw.zsh" ] && source "$HOME/.openclaw/completions/openclaw.zsh"
