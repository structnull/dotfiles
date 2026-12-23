# ==============================================================================
# Non-interactive guard (keeps scp/rsync/scripts clean and fast)
# ==============================================================================
[[ $- != *i* ]] && return

# System defaults (Arch/CachyOS uses /etc/bash.bashrc; Fedora uses /etc/bashrc)
if [[ -r /etc/bash.bashrc ]]; then
  source /etc/bash.bashrc
elif [[ -r /etc/bashrc ]]; then
  source /etc/bashrc
fi


export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

_add_path_front() {
  [[ -d "$1" && ":$PATH:" != *":$1:"* ]] && PATH="$1:$PATH"
}

_add_path_front "$HOME/bin"
_add_path_front "$HOME/.local/bin"
_add_path_front "$HOME/.cargo/bin"
export PATH


# ==============================================================================
# Environment (synced with .zshrc)
# ==============================================================================
export LANG="en_US.UTF-8"
export EDITOR="nvim"
export VISUAL="nvim"
export MANPAGER="nvim +Man!"
export BROWSER="helium-browser"
export TRUEBROWSER="helium-browser"
export BAT_THEME="base16-256"


# ==============================================================================
# History & Shell Options
# ==============================================================================
HISTSIZE=50000
HISTFILESIZE=50000
HISTCONTROL=ignoreboth:erasedups
HISTIGNORE="ls:ll:la:exit:clear:history"

shopt -s histappend     # Append rather than overwrite history on exit
shopt -s checkwinsize   # Update LINES/COLUMNS after every command
shopt -s autocd         # cd by typing a directory name
shopt -s cdspell        # Fix minor typos in cd paths
shopt -s globstar       # Enable ** recursive globbing
shopt -s nocaseglob     # Case-insensitive globbing


# ==============================================================================
# Helper Functions
# ==============================================================================
ex() {
  [[ -n "${1-}" ]] || {
    echo "usage: ex <archive>"
    return 1
  }

  if [[ -f "$1" ]]; then
    case "$1" in
      *.tar.bz2) tar xjvf "$1" ;;
      *.tar.gz)  tar xzvf "$1" ;;
      *.bz2)     bunzip2 -v "$1" ;;
      *.rar)     unrar x -y "$1" ;;
      *.gz)      gunzip -v "$1" ;;
      *.tar)     tar xvf "$1" ;;
      *.tbz2)    tar xjvf "$1" ;;
      *.tgz)     tar xzvf "$1" ;;
      *.zip)     unzip "$1" ;;
      *.Z)       uncompress -v "$1" ;;
      *.7z)      7z x "$1" ;;
      *.deb)     ar x "$1" ;;
      *.tar.xz)  tar xvJf "$1" ;;
      *.tar.zst) tar --zstd -xvf "$1" ;;
      *) echo "'$1' cannot be extracted" ;;
    esac
  else
    echo "'$1' is not a valid file"
  fi
}

mkcd() {
  [[ -n "${1-}" ]] || { echo "usage: mkcd <dir>"; return 1; }
  mkdir -p -- "$1" && cd -- "$1"
}

yy() {
  local tmp cwd
  tmp="$(mktemp -t yazi-cwd.XXXXXX)" || return 1
  yazi "$@" --cwd-file="$tmp"
  if [[ -r "$tmp" ]]; then
    cwd="$(<"$tmp")"
    [[ -n "$cwd" && "$cwd" != "$PWD" ]] && cd -- "$cwd"
  fi
  rm -f -- "$tmp"
}

alias ls='ls -h --color=auto'
alias ll='ls -Alh'
alias la='ls -aFh --color=auto'
alias lx='ls -lXBh'
alias lk='ls -lSrh'
alias lc='ls -lcrh'
alias lu='ls -lurh'
alias lr='ls -lRh'
alias lt='ls -ltrh'
alias grep='grep --color=auto'
alias v='nvim'
alias vim='nvim'
alias reload='exec bash'
alias topcpu='ps -eo pcpu,pid,user,args --sort=-pcpu | head -n 11'


# ==============================================================================
# skim (sk)
# ==============================================================================
if command -v sk >/dev/null 2>&1; then
  if command -v fd >/dev/null 2>&1; then
    export SKIM_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
    export SKIM_CTRL_T_COMMAND="$SKIM_DEFAULT_COMMAND"
    export SKIM_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'
  fi
  export SKIM_DEFAULT_OPTIONS='--height 50% --layout=reverse --border --info=inline'
  export SKIM_CTRL_T_OPTS='--preview "[ -f {} ] && bat --color=always --style=numbers --line-range=:500 {} 2>/dev/null || ([ -d {} ] && ls -la --color=always {})"'
  export SKIM_ALT_C_OPTS='--preview "ls -la --color=always {}"'
  [[ -r /usr/share/skim/key-bindings.bash ]] && source /usr/share/skim/key-bindings.bash
fi

if command -v yazi >/dev/null 2>&1; then
  bind -x '"\C-f": yy'
fi


# ==============================================================================
# Prompt (Starship cached, ANSI fallback without tput forks)
# ==============================================================================
_bash_cache_dir="$XDG_CACHE_HOME/bash"
if [[ -t 1 && "$TERM" != "dumb" ]] && command -v starship >/dev/null 2>&1; then
  [[ -d "$_bash_cache_dir" ]] || mkdir -p "$_bash_cache_dir"
  _starship_cache="$_bash_cache_dir/starship.bash"
  _starship_bin="$(command -v starship)"
  if [[ ! -r "$_starship_cache" || "$_starship_bin" -nt "$_starship_cache" ]]; then
    starship init bash --print-full-init >| "$_starship_cache" 2>/dev/null || rm -f "$_starship_cache"
  fi
  [[ -r "$_starship_cache" ]] && source "$_starship_cache"
  unset _starship_cache _starship_bin
else
  PS1='\[\e[33m\]\u\[\e[31m\]@\[\e[32m\]\h:\[\e[36m\]\w\[\e[31m\]\$\[\e[0m\] '
fi
unset _bash_cache_dir


# ==============================================================================
# Kitty Shell Integration
# ==============================================================================
# BEGIN_KITTY_SHELL_INTEGRATION
if [[ -n "${KITTY_INSTALLATION_DIR-}" && -e "$KITTY_INSTALLATION_DIR/shell-integration/bash/kitty.bash" ]]; then
  source "$KITTY_INSTALLATION_DIR/shell-integration/bash/kitty.bash"
fi
# END_KITTY_SHELL_INTEGRATION
