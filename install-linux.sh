#!/usr/bin/env bash
# shellcheck shell=bash
set -euo pipefail

abort() {
    printf '%s\n' "$*" >&2
    exit 1
}

require_commands() {
    local command_name missing=
    for command_name in "$@"; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            missing+=" $command_name"
        fi
    done
    [[ -z "$missing" ]] || abort "Missing required commands:$missing"
}

dry_run=0
clone_repos=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) dry_run=1 ;;
        --clone-repos) clone_repos=1 ;;
        -h|--help)
            printf 'Usage: bash install.sh [--dry-run] [--clone-repos]\n'
            exit 0
            ;;
        *) abort "Unknown argument: $arg" ;;
    esac
done

[[ -r /etc/os-release ]] || abort "Cannot identify Linux without /etc/os-release."
# shellcheck disable=SC1091
source /etc/os-release
case "${ID:-}" in
    ubuntu)
        distribution=ubuntu
        package_manager=apt-get
        getent_package=libc-bin
        chsh_package=passwd
        ssh_package=openssh-client
        ;;
    arch)
        distribution=archlinux
        package_manager=pacman
        getent_package=glibc
        chsh_package=util-linux
        ssh_package=openssh
        ;;
    *) abort "Unsupported Linux distribution: ${ID:-unknown}." ;;
esac
username='the current user'
if (( EUID == 0 )); then
    username=gaopal
    (( ! clone_repos )) || abort "Run --clone-repos as the user who should own the repositories."
fi

prerequisites=(dirname)
if (( ! dry_run )); then
    prerequisites+=("$package_manager")
    if (( EUID != 0 )); then
        prerequisites+=(sudo)
    fi
fi
require_commands "${prerequisites[@]}"
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

read_login_shell() {
    local account account_uid status
    if (( EUID != 0 )); then
        username=$(id -un) || abort "Cannot identify the current user."
    fi
    if account=$(getent passwd "$username"); then
        IFS=: read -r _ _ account_uid _ _ _ login_shell <<< "$account"
        [[ "$account_uid" =~ ^[1-9][0-9]*$ ]] || abort "Expected a non-root account for $username."
        configure_shell=1
    else
        status=$?
        if (( EUID == 0 && status == 2 )); then
            configure_shell=0
            login_shell=
        else
            abort "Cannot look up the local account $username."
        fi
    fi
}

configure_shell=1
login_shell=
if command -v getent >/dev/null && { (( EUID == 0 )) || command -v id >/dev/null; }; then
    read_login_shell
fi

run() {
    if (( dry_run )); then
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

run_admin() {
    if (( EUID == 0 )); then
        run "$@"
    else
        run sudo "$@"
    fi
}

package_file="$root/packages/$distribution.txt"
packages=()
while IFS= read -r package || [[ -n "$package" ]]; do
    [[ -z "$package" || "$package" == \#* ]] && continue
    packages+=("$package")
done < "$package_file"
(( ${#packages[@]} > 0 )) || abort "No packages listed in $package_file."

add_missing_command_package() {
    local command_name=$1 provider=$2 listed_package
    if command -v "$command_name" >/dev/null 2>&1; then
        return
    fi
    for listed_package in "${packages[@]}"; do
        if [[ "$listed_package" == "$provider" ]]; then
            return
        fi
    done
    packages+=("$provider")
}

if (( EUID != 0 )); then
    add_missing_command_package id coreutils
fi
add_missing_command_package getent "$getent_package"
add_missing_command_package zsh zsh
if (( configure_shell )) && [[ "$login_shell" != */zsh ]]; then
    add_missing_command_package chsh "$chsh_package"
    add_missing_command_package grep grep
fi
if (( clone_repos )); then
    add_missing_command_package mkdir coreutils
    add_missing_command_package git git
    add_missing_command_package ssh "$ssh_package"
fi

if [[ "$distribution" == ubuntu ]]; then
    run_admin "$package_manager" update
    run_admin "$package_manager" install -- "${packages[@]}"
else
    run_admin "$package_manager" -Syu --needed -- "${packages[@]}"
fi

if (( ! dry_run )); then
    required=(getent zsh)
    if (( EUID != 0 )); then
        required+=(id)
    fi
    if (( clone_repos )); then
        required+=(mkdir git ssh)
    fi
    require_commands "${required[@]}"
    read_login_shell
fi

if (( ! configure_shell )); then
    printf 'Account %s does not exist. Skipping the login shell change.\n' "$username"
elif [[ "$login_shell" == */zsh ]]; then
    printf '%s already uses zsh as the login shell.\n' "$username"
elif (( dry_run )); then
    printf '  Set the login shell for %s to the installed, registered zsh.\n' "$username"
else
    require_commands chsh grep
    registered_shells=$(getent shells) || abort "Cannot look up registered login shells."
    zsh_path=
    for candidate in /usr/bin/zsh /bin/zsh; do
        if [[ -x "$candidate" ]] && grep -Fxq -- "$candidate" <<< "$registered_shells"; then
            zsh_path=$candidate
            break
        fi
    done
    [[ -n "$zsh_path" ]] || abort "The installed zsh is missing from the registered login shells."
    run_admin chsh -s "$zsh_path" "$username"
    read_login_shell
    [[ "$login_shell" == "$zsh_path" ]] || abort "The login shell did not change for $username."
    printf 'Log out and back in to start using zsh.\n'
fi

if (( clone_repos )); then
    git_dir="$HOME/git"
    run mkdir -p "$git_dir"
    while IFS= read -r repo || [[ -n "$repo" ]]; do
        [[ -z "$repo" || "$repo" == \#* ]] && continue
        [[ "$repo" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]] || abort "Invalid repository name: $repo"
        owner=gaopal
        if [[ "$repo" == home ]]; then
            owner=gaopengfei
        fi
        destination="$git_dir/$repo"
        if [[ -e "$destination" || -L "$destination" ]]; then
            printf 'Keeping existing path %s.\n' "$destination"
            continue
        fi
        run git clone "git@github.com:$owner/$repo.git" "$destination"
    done < "$root/github-repos.txt"
fi
