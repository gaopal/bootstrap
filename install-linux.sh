#!/usr/bin/env bash
# shellcheck shell=bash
set -euo pipefail

abort() {
    printf '%s\n' "$*" >&2
    exit 1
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
    ubuntu) distribution=ubuntu ;;
    arch) distribution=archlinux ;;
    *) abort "Unsupported Linux distribution: ${ID:-unknown}." ;;
esac
(( EUID != 0 )) || abort "Run this installer as the regular user whose login shell should change."

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
username=$(id -un)
account=$(getent passwd "$username") || abort "Cannot look up the local account $username."
login_shell=${account##*:}

run() {
    if (( dry_run )); then
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

package_file="$root/packages/$distribution.txt"
packages=()
while IFS= read -r package || [[ -n "$package" ]]; do
    [[ -z "$package" || "$package" == \#* ]] && continue
    packages+=("$package")
done < "$package_file"
(( ${#packages[@]} > 0 )) || abort "No packages listed in $package_file."

if [[ "$distribution" == ubuntu ]]; then
    run sudo apt-get update
    run sudo apt-get install -- "${packages[@]}"
else
    run sudo pacman -Syu --needed -- "${packages[@]}"
fi

if [[ "$login_shell" == */zsh ]]; then
    printf '%s already uses zsh as the login shell.\n' "$username"
elif (( dry_run )); then
    printf '  Set the login shell for %s to the installed, registered zsh.\n' "$username"
else
    registered_shells=$(getent shells) || abort "Cannot look up registered login shells."
    zsh_path=
    for candidate in /usr/bin/zsh /bin/zsh; do
        if [[ -x "$candidate" ]] && grep -Fxq -- "$candidate" <<< "$registered_shells"; then
            zsh_path=$candidate
            break
        fi
    done
    [[ -n "$zsh_path" ]] || abort "The installed zsh is missing from the registered login shells."
    run sudo chsh -s "$zsh_path" "$username"
    account=$(getent passwd "$username") || abort "Cannot verify the login shell for $username."
    [[ "${account##*:}" == "$zsh_path" ]] || abort "The login shell did not change for $username."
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
