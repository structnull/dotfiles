# ==============================================================================
# XDG Base Directories & Core Helpers
# ==============================================================================
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

ZSH_CACHE_DIR="$XDG_CACHE_HOME/zsh"
[[ -d "$ZSH_CACHE_DIR" ]] || mkdir -p "$ZSH_CACHE_DIR"

typeset -U path PATH fpath FPATH

command_exists() {
  (( $+commands[$1] ))
}

safe_source() {
  [[ -r "$1" ]] && source "$1"
}

add_path_front() {
  [[ -d "$1" ]] && path=("$1" $path)
}

add_path_back() {
  [[ -d "$1" ]] && path+=("$1")
}

# Cache generated shell init scripts and rebuild only when the binary updates.
cached_eval() {
  local name="$1" bin="$2"
  shift 2
  local bin_path="${commands[$bin]-}"
  [[ -n "$bin_path" ]] || return 1

  local cache="$ZSH_CACHE_DIR/${name}.zsh"
  if [[ ! -r "$cache" || "$bin_path" -nt "$cache" ]]; then
    "$@" >| "$cache" 2>/dev/null || { rm -f "$cache"; return 1; }
    zcompile "$cache" 2>/dev/null
  fi
  source "$cache"
}


# ==============================================================================
# Environment & PATH
# ==============================================================================
unset LINES COLUMNS

export EDITOR="nvim"
export VISUAL="nvim"
export READER="zathura"
export TERMINAL="kitty"
export BROWSER="helium-browser"
export TRUEBROWSER="helium-browser"
export VIDEO="mpv"
export IMAGE="imv"
export OPENER="mimeopen"
export LANG="en_US.UTF-8"
export COLORTERM="truecolor"
export MANPAGER="nvim +Man!"
export BAT_THEME="base16-256"

# export JAVA_HOME="/usr/lib/jvm/java-17-openjdk"
export ANDROID_SDK_ROOT="$HOME/Android/Sdk"
export CHROME_EXECUTABLE="/usr/bin/helium-browser"
export XCURSOR_PATH="${XCURSOR_PATH:+$XCURSOR_PATH:}$HOME/.local/share/icons"

add_path_front "$HOME/.local/bin"
add_path_front "$HOME/.cargo/bin"
[[ -n ${JAVA_HOME-} ]] && add_path_front "$JAVA_HOME/bin"
add_path_back "$HOME/.pub-cache/bin"
add_path_back "$HOME/.spicetify"
export PATH

# Android SDK tools if you need them:
# add_path_back "$ANDROID_SDK_ROOT/cmdline-tools/latest/bin"
# add_path_back "$ANDROID_SDK_ROOT/platform-tools"
# add_path_back "$ANDROID_SDK_ROOT/tools/bin"
# add_path_back "$ANDROID_SDK_ROOT/emulator"


# ==============================================================================
# Shell Options & History
# ==============================================================================
HISTSIZE=50000
SAVEHIST=50000
HISTFILE="$HOME/.zsh_history"

setopt autocd
setopt auto_pushd
setopt pushd_ignore_dups
setopt pushd_silent
setopt correct
setopt extendedglob
setopt extended_history
setopt hist_expire_dups_first
setopt hist_find_no_dups
setopt hist_ignore_all_dups
setopt hist_ignore_space
setopt hist_reduce_blanks
setopt hist_save_no_dups
setopt hist_verify
setopt interactive_comments
setopt nocaseglob
setopt nocheckjobs
setopt nobeep
setopt numericglobsort
setopt rcexpandparam
setopt share_history


# ==============================================================================
# Colors (LS_COLORS for completions and ls)
# ==============================================================================
cached_eval dircolors dircolors dircolors -b


# ==============================================================================
# Completions (cached 24h to skip repeated compaudit overhead)
# ==============================================================================
zmodload zsh/complist
autoload -Uz compinit edit-command-line add-zle-hook-widget

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list \
  'm:{a-zA-Z}={A-Za-z}' \
  'r:|[._-]=* r:|=*' \
  'l:|=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{blue}-- %d --%f'
zstyle ':completion:*:warnings' format '%F{red}-- no matches found --%f'
zstyle ':completion:*' rehash true
zstyle ':completion:*' accept-exact '*(N)'
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "$ZSH_CACHE_DIR/zcompcache"

_comp_options+=(globdots)

_zcompdump="$ZSH_CACHE_DIR/zcompdump-${ZSH_VERSION}"
_zcompdump_stale=(${_zcompdump}(#qNmh+24))
if [[ -r "$_zcompdump" && ${#_zcompdump_stale} -eq 0 ]]; then
  compinit -C -d "$_zcompdump"
else
  compinit -d "$_zcompdump"
  { zcompile "$_zcompdump" } &!
fi
unset _zcompdump _zcompdump_stale


# ==============================================================================
# Plugins via Antidote (auto-install + static compiled bundle)
# ==============================================================================
export ZSH_AUTOSUGGEST_MANUAL_REBIND=1
export ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=20
export ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# Set vi mode before plugins/keybindings
bindkey -v
export KEYTIMEOUT=1

_bind_clipboard_keys() {
  if (( $+widgets[zsh-system-clipboard-vicmd-vi-yank-eol] )); then
    bindkey -M vicmd Y zsh-system-clipboard-vicmd-vi-yank-eol
  fi
}

ANTIDOTE_DIR="$XDG_DATA_HOME/antidote"
if [[ ! -r "$ANTIDOTE_DIR/antidote.zsh" ]] && command_exists git; then
  git clone --depth=1 https://github.com/mattmc3/antidote.git "$ANTIDOTE_DIR"
fi

if [[ -r "$ANTIDOTE_DIR/antidote.zsh" ]]; then
  # Lazy-load `antidote` CLI for interactive commands like `antidote update`
  fpath=("$ANTIDOTE_DIR/functions" $fpath)
  autoload -Uz antidote

  _zsh_plugins_txt="${ZDOTDIR:-$HOME}/.zsh_plugins.txt"
  _zsh_plugins_zsh="$ZSH_CACHE_DIR/zsh_plugins.zsh"

  if [[ -r "$_zsh_plugins_txt" ]]; then
    if [[ ! -r "$_zsh_plugins_zsh" || "$_zsh_plugins_txt" -nt "$_zsh_plugins_zsh" ]]; then
      (
        source "$ANTIDOTE_DIR/antidote.zsh"
        antidote bundle <"$_zsh_plugins_txt" >| "$_zsh_plugins_zsh"
      ) && zcompile "$_zsh_plugins_zsh" 2>/dev/null
    fi
    safe_source "$_zsh_plugins_zsh"
    if (( $+functions[zsh-defer] )); then
      zsh-defer -c '_bind_clipboard_keys'
    else
      _bind_clipboard_keys
    fi
  fi
  unset _zsh_plugins_txt _zsh_plugins_zsh
fi


# ==============================================================================
# Helpers (defined before ZLE widgets that reference them)
# ==============================================================================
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

mkcd() {
  [[ -n "$1" ]] || { echo "usage: mkcd <dir>"; return 1; }
  mkdir -p -- "$1" && cd -- "$1"
}

ex() {
  [[ -n "$1" ]] || {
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

mp3() {
  mkdir -p "$HOME/Music/yt" || return 1
  yt-dlp \
    --ignore-errors \
    -f bestaudio \
    --extract-audio \
    --audio-format mp3 \
    --audio-quality 0 \
    -o "$HOME/Music/yt/%(title)s.%(ext)s" \
    "$1"
}


# ==============================================================================
# Vi Mode Extensions, Built-in Text Objects/Surround, Cursor & ZLE Widgets
# ==============================================================================
# Built-in vi text objects (ci", di(, etc.) and surround (ysiw", cs"', ds")
autoload -Uz select-bracketed select-quoted surround
zle -N select-bracketed
zle -N select-quoted
zle -N delete-surround surround
zle -N add-surround surround
zle -N change-surround surround

for _m in visual viopp; do
  for _c in {a,i}${(s..)^:-'()[]{}<>bB'}; do
    bindkey -M $_m $_c select-bracketed
  done
  for _c in {a,i}${(s..)^:-"'\"\`"}; do
    bindkey -M $_m $_c select-quoted
  done
done
unset _m _c

bindkey -M vicmd cs change-surround
bindkey -M vicmd ds delete-surround
bindkey -M vicmd ys add-surround
bindkey -M visual S add-surround

# Completion menu navigation
zmodload zsh/complist
bindkey -M menuselect 'h' vi-backward-char
bindkey -M menuselect 'j' vi-down-line-or-history
bindkey -M menuselect 'k' vi-up-line-or-history
bindkey -M menuselect 'l' vi-forward-char

# Edit command line in $EDITOR
zle -N edit-command-line
bindkey -M viins '^e' edit-command-line
bindkey -M vicmd '^e' edit-command-line
bindkey -M viins '^?' backward-delete-char

# Prefix-based Up/Down history search
[[ -n ${terminfo[kcuu1]-} ]] && bindkey "${terminfo[kcuu1]}" history-beginning-search-backward
[[ -n ${terminfo[kcud1]-} ]] && bindkey "${terminfo[kcud1]}" history-beginning-search-forward
bindkey '^[[A' history-beginning-search-backward
bindkey '^[[B' history-beginning-search-forward
bindkey '^[OA' history-beginning-search-backward
bindkey '^[OB' history-beginning-search-forward

# Clean Ctrl+F file manager widget (yazi) — does not pollute history or buffer
_yazi_widget() {
  local old_pwd="$PWD"
  yy </dev/tty
  if [[ "$PWD" != "$old_pwd" ]]; then
    local fn
    for fn in $precmd_functions; do
      "$fn"
    done
  fi
  zle reset-prompt
}
zle -N _yazi_widget
bindkey -M viins '^f' _yazi_widget
bindkey -M vicmd '^f' _yazi_widget

# Ctrl+Z on an empty line foregrounds the suspended job (e.g. nvim)
_fancy_ctrl_z() {
  if [[ $#BUFFER -eq 0 ]]; then
    BUFFER="fg"
    zle accept-line -w
  else
    zle push-input -w
    zle clear-screen -w
  fi
}
zle -N _fancy_ctrl_z
bindkey -M viins '^z' _fancy_ctrl_z
bindkey -M vicmd '^z' _fancy_ctrl_z

# Vi cursor shape switching via add-zle-hook-widget (preserves zsh-autocomplete hooks)
_cursor_keymap_select() {
  if [[ $KEYMAP == vicmd || $1 == block ]]; then
    [[ -t 1 ]] && printf '\e[1 q'
  else
    [[ -t 1 ]] && printf '\e[5 q'
  fi
}

_cursor_line_init() {
  zle -K viins
  [[ -t 1 ]] && printf '\e[5 q'
}

add-zle-hook-widget keymap-select _cursor_keymap_select
add-zle-hook-widget line-init _cursor_line_init


# ==============================================================================
# skim (sk — Rust fuzzy finder + fd + bat previews)
# ==============================================================================
if command_exists sk; then
  export SKIM_COMPLETION_OPTS="--multi"
  if command_exists fd; then
    export SKIM_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
    export SKIM_CTRL_T_COMMAND="$SKIM_DEFAULT_COMMAND"
    export SKIM_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'

    _skim_compgen_path() {
      fd --hidden --follow --exclude .git . "$1"
    }
    _skim_compgen_dir() {
      fd --type d --hidden --follow --exclude .git . "$1"
    }
  else
    export SKIM_DEFAULT_COMMAND='rg --files --hidden --follow -g "!.git"'
    export SKIM_CTRL_T_COMMAND="$SKIM_DEFAULT_COMMAND"
  fi

  export SKIM_DEFAULT_OPTIONS='--height 50% --layout=reverse --border --info=inline'
  export SKIM_CTRL_T_OPTS='--preview "[ -f {} ] && bat --color=always --style=numbers --line-range=:500 {} 2>/dev/null || ([ -d {} ] && ls -la --color=always {})"'
  export SKIM_ALT_C_OPTS='--preview "ls -la --color=always {}"'

  if [[ -r /usr/share/skim/key-bindings.zsh ]]; then
    source /usr/share/skim/key-bindings.zsh
  else
    cached_eval skim sk sk --shell zsh --shell-bindings
  fi

  bindkey -M vicmd '^t' skim-file-widget
  bindkey -M vicmd '^r' skim-history-widget
  bindkey -M vicmd '\ec' skim-cd-widget
fi


# ==============================================================================
# Named Directories & Aliases
# ==============================================================================
hash -d win=/media/windows
hash -d bkup=/media/windows/stuff/dotfiles

alias neofetch='fastfetch'
alias scrcpy='SDL_VIDEODRIVER=wayland scrcpy'
alias ls='ls -Gh --color=auto'
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias ta='tmux attach-session'
alias v='nvim'
alias vim='nvim'
alias win='/media/windows/'
alias bkup='/media/windows/stuff/dotfiles'
alias dir='dir --color=auto'
alias vdir='vdir --color=auto'
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
alias py='python3'
alias paclist="pacman -Qq | sk --preview 'pacman -Qil {}' --layout=reverse --bind 'enter:execute(pacman -Qil {} | less)'"
alias zshrc='nvim ~/.zshrc'
alias zplugs='nvim ~/.zsh_plugins.txt'
alias reload='exec zsh'
alias wttr='curl wttr.in'
alias cava='TERM=st-256color cava'
alias code='codium'
alias tod='nvim $(date +%Y-%m-%d).md'
alias deck='STEAM_MULTIPLE_XWAYLANDS=1 gamescope -W 1920 -H 1080 -f --xwayland-count 2 -r 60 -e --prefer-vk-device 8086:9a60 --adaptive-sync -- steam -gamepadui -steamdeck --pipewire-dmabuf'


# ==============================================================================
# Prompt (Starship, cached init)
# ==============================================================================
if [[ -t 1 && "$TERM" != "dumb" ]] && command_exists starship; then
  cached_eval starship starship starship init zsh
else
  PROMPT='%F{yellow}%n%f%F{magenta}@%f%F{blue}%m%f %~ %F{green}❯%f '
fi
