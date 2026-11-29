#!/usr/bin/env bash
set -euo pipefail

if (( $# )) && [[ $# != 1 || $1 != --install-only ]]; then
    printf 'Usage: bash setup-oh-my-zsh.sh [--install-only]\n' >&2
    exit 1
fi

if (( EUID == 0 )); then
    printf 'Run Oh My Zsh setup as the user who will use it.\n' >&2
    exit 1
fi

cd -- "$HOME"
config_dir=${ZDOTDIR:-$HOME}
zshrc="$config_dir/.zshrc"
omz_dir=${ZSH:-$HOME/.oh-my-zsh}

if [[ ! -f "$omz_dir/oh-my-zsh.sh" || ! -r "$omz_dir/oh-my-zsh.sh" ]]; then
    if [[ -e "$omz_dir" || -L "$omz_dir" ]]; then
        printf 'Cannot reuse incomplete Oh My Zsh installation at %s.\n' "$omz_dir" >&2
        exit 1
    fi
    git clone --depth 1 -- https://github.com/ohmyzsh/ohmyzsh.git "$omz_dir"
fi
[[ -f "$omz_dir/oh-my-zsh.sh" && -r "$omz_dir/oh-my-zsh.sh" ]] || {
    printf 'Oh My Zsh loader is missing from %s.\n' "$omz_dir" >&2
    exit 1
}

if (( $# )); then
    exit 0
fi

if [[ -e "$zshrc" || -L "$zshrc" ]]; then
    if [[ ! -f "$zshrc" || ! -r "$zshrc" ]]; then
        printf 'Cannot read zsh configuration at %s.\n' "$zshrc" >&2
        exit 1
    fi
    if grep -Eq '^[[:blank:]]*(source|[.])[[:blank:]]+.*oh-my-zsh[.]sh' "$zshrc" ||
        grep -Eq '^[[:blank:]]*source "[$]dotfiles_zsh/oh-my-zsh[.]zsh"[[:blank:]]*$' "$zshrc"; then
        exit 0
    fi
fi

mkdir -p -- "$config_dir"
{
    printf '\n# Oh My Zsh added by bootstrap\n'
    if [[ "$omz_dir" == "$HOME/.oh-my-zsh" ]]; then
        # Preserve variable references for zsh startup.
        # shellcheck disable=SC2016
        printf '%s\n' 'export ZSH="${ZSH:-$HOME/.oh-my-zsh}"'
    else
        printf 'export ZSH=%q\n' "$omz_dir"
    fi
    # shellcheck disable=SC2016
    printf '%s\n' \
        '(( ${+ZSH_THEME} )) || ZSH_THEME="robbyrussell"' \
        '(( ${+plugins} )) || plugins=(git)' \
        'source "$ZSH/oh-my-zsh.sh"'
} >> "$zshrc"
