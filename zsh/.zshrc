# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time Oh My Zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
# Empty on purpose: Starship draws the prompt (see "Init Starship" below), so
# loading an Oh My Zsh theme first is wasted work.
ZSH_THEME=""

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)

# Homebrew. Login shells already get this from ~/.zprofile, so only pay for the
# `brew shellenv` process when the environment did not come through (a non-login
# shell started from something that never ran .zprofile).
if [[ -z $HOMEBREW_PREFIX ]]; then
    if [ -x "/opt/homebrew/bin/brew" ]; then
        eval "$(/opt/homebrew/bin/brew shellenv zsh)"
    elif [ -x "/usr/local/bin/brew" ]; then
        eval "$(/usr/local/bin/brew shellenv zsh)"
    fi
fi

# Completion directories have to be on fpath BEFORE Oh My Zsh loads, because it
# runs compinit exactly once. Adding them afterwards would need a second compinit
# (~18ms per shell). fpath is not inherited by nested shells, so set it every time.
typeset -U fpath
fpath=(~/.zfunc ${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/share/zsh/site-functions} $fpath)

source $ZSH/oh-my-zsh.sh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='nvim'
# fi

# Compilation flags
# export ARCHFLAGS="-arch $(uname -m)"

# Set personal aliases, overriding those provided by Oh My Zsh libs,
# plugins, and themes. Aliases can be placed here, though Oh My Zsh
# users are encouraged to define aliases within a top-level file in
# the $ZSH_CUSTOM folder, with .zsh extension. Examples:
# - $ZSH_CUSTOM/aliases.zsh
# - $ZSH_CUSTOM/macos.zsh
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"
export NVM_DIR="$HOME/.nvm"

# Deliberately NOT sourcing nvm.sh at startup. Doing so costs ~46s per shell here:
# nvm forks 100+ subprocesses resolving the `lts/*` default alias, and every process
# launch on this machine pays ~0.3s to SentinelOne's exec hook. Instead, put the
# newest installed node on PATH with a glob (no subprocesses at all), and load nvm
# itself lazily on first use.
_nvm_bin=("$NVM_DIR"/versions/node/*/bin(N/om[1]))   # N=skip if none, /=dirs, om=newest first
(( $#_nvm_bin )) && path=("$_nvm_bin[1]" $path)
unset _nvm_bin

# First `nvm` call pays the load cost, then hands off to the real function.
nvm() {
    unset -f nvm
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
    nvm "$@"
}


# --- CUSTOM CONFIG START ---

# History
HISTSIZE=50000
SAVEHIST=50000
HISTFILE=~/.zsh_history
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_FIND_NO_DUPS
setopt SHARE_HISTORY

# Homebrew is set up near the top of this file, before Oh My Zsh. Its bin dirs are
# put back in front here so they stay ahead of the nvm node added above: `node`
# resolves to Homebrew's, as it did when `brew shellenv` ran at this point.
[[ -n $HOMEBREW_PREFIX ]] && path=($HOMEBREW_PREFIX/bin $HOMEBREW_PREFIX/sbin $path)

# Aliases for modern tools (interactive-only: eza/bat probe terminal and hang in non-TTY)
if [[ -o interactive ]]; then
    alias ls="eza --icons"
    alias ll="eza --icons -l"
    alias tree="eza --icons --tree"
    alias cat="bat --paging=never"
fi

# General aliases
alias ..="cd .."
alias ...="cd ../.."
alias grep="grep --color=auto"
alias df="df -h"
alias du="du -sh"
alias mkdir="mkdir -p"

# Zellij — terminal IDE workspace (Helix + yazi + lazygit + shell)
#   dev  → open the "dev" workspace; creates it (with the layout) if missing,
#          otherwise re-attaches to the running/saved one.
dev() {
    if ! zellij list-sessions -s 2>/dev/null | grep -qx 'dev'; then
        zellij --layout dev attach --create-background dev 2>/dev/null
    fi
    zellij attach --force-run-commands dev
}

# Use Helix as the default editor (git commits, $EDITOR-aware tools, etc.)
export EDITOR="hx"
export VISUAL="hx"

# Source a tool's shell-init script from a cache file instead of running the tool
# on every shell start. The cache is rebuilt when the tool's real path changes
# (a Homebrew upgrade moves it to a new Cellar directory) or its binary is newer.
# To force a rebuild: rm ~/.cache/zsh/*-init.zsh
#   usage: _cached_init <tool> <args that print the init script>
_cached_init() {
    local bin=${commands[$1]:A} cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/$1-init.zsh stamp=
    [[ -n $bin ]] || return 0
    [[ -r $cache ]] && IFS= read -r stamp < $cache
    if [[ $stamp != "# $bin" || $bin -nt $cache ]]; then
        mkdir -p ${cache:h}
        { print -r -- "# $bin"; "$@" } >| $cache.$$ && mv -f $cache.$$ $cache || { rm -f $cache.$$; eval "$("$@")"; return }
    fi
    source $cache
}

# Init Starship
_cached_init starship init zsh

# Init Zoxide
_cached_init zoxide init zsh

# fzf — Catppuccin Mocha colors
export FZF_DEFAULT_OPTS="
  --color=fg:#cdd6f4,bg:#1e1e2e,hl:#f38ba8
  --color=fg+:#cdd6f4,bg+:#313244,hl+:#f38ba8
  --color=border:#6c7086,header:#f38ba8,gutter:#1e1e2e
  --color=spinner:#f5e0dc,info:#cba6f7,separator:#6c7086
  --color=pointer:#f5e0dc,marker:#b4befe,prompt:#cba6f7"

# Make fzf use bat for file previews
export FZF_CTRL_T_OPTS="
  --preview 'if [ -d {} ]; then eza --tree --color=always {} | head -200; else bat -n --color=always --line-range :500 {}; fi'
  --bind '?:toggle-preview'"

export FZF_CTRL_R_OPTS="--reverse --preview 'echo {}' --preview-window=down:3:wrap"
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always {} | head -100'"
# --- CUSTOM CONFIG END ---

export PATH="$HOME/.local/bin:$HOME/go/bin:$PATH"

# fzf key bindings and completion (what ~/.fzf.zsh does, minus the process launch)
_cached_init fzf --zsh

# --- GitHub account routing by directory -------------------------------------
# git identity and push auth are handled by ~/.gitconfig includeIf rules and the
# github-* SSH aliases. The gh CLI has neither: it keeps ONE globally active
# account, so `gh pr create` in an engagement repo would use whatever was last
# switched to. GH_CONFIG_DIR gives each engagement its own gh config and its own
# auth, chosen by where you are rather than what you remember.
# The engagement is the first path segment under ~/Documents; if a matching
# ~/.config/gh-<name> exists, gh uses it. Registering an engagement therefore
# needs no edit here — add-engagement creates the directory and that is enough.
gh() {
  local rel="${PWD#$HOME/Documents/}"
  if [[ "$rel" != "$PWD" ]]; then
    local dir="$HOME/.config/gh-${${rel%%/*}:l}"
    if [[ -d "$dir" ]]; then
      GH_CONFIG_DIR="$dir" command gh "$@"
      return
    fi
  fi
  command gh "$@"
}

# No compinit here: ~/.zfunc is added to fpath before Oh My Zsh loads (see top),
# and Oh My Zsh runs compinit itself.
