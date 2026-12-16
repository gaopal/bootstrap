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
        useradd_package=passwd
        ssh_package=openssh-client
        ;;
    arch)
        distribution=archlinux
        package_manager=pacman
        getent_package=glibc
        chsh_package=util-linux
        useradd_package=shadow
        ssh_package=openssh
        ;;
    *) abort "Unsupported Linux distribution: ${ID:-unknown}." ;;
esac

wsl=0
if [[ -n "${WSL_DISTRO_NAME:-}" || -n "${WSL_INTEROP:-}" ]]; then
    wsl=1
elif [[ -r /proc/sys/kernel/osrelease ]] && (
    read -r kernel_release < /proc/sys/kernel/osrelease
    shopt -s nocasematch
    [[ "$kernel_release" == *microsoft* || "$kernel_release" == *wsl* ]]
); then
    wsl=1
fi

username='the current user'
if (( EUID == 0 )); then
    username=gaopengfei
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
platform_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
oh_my_zsh_setup="$platform_dir/../../scripts/setup-oh-my-zsh.sh"

read_login_shell() {
    local account account_uid status
    if (( EUID != 0 )); then
        username=$(id -un) || abort "Cannot identify the current user."
    fi
    if account=$(getent passwd "$username"); then
        IFS=: read -r _ _ account_uid _ _ _ login_shell <<< "$account"
        [[ "$account_uid" =~ ^[1-9][0-9]*$ ]] || abort "Expected a non-root account for $username."
        account_exists=yes
    else
        status=$?
        if (( EUID == 0 && status == 2 )); then
            account_exists=no
            login_shell=
        else
            abort "Cannot look up the local account $username."
        fi
    fi
}

account_exists=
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

package_file="$platform_dir/packages/$distribution.txt"
packages=()
while IFS= read -r package || [[ -n "$package" ]]; do
    [[ -z "$package" || "$package" == \#* ]] && continue
    packages+=("$package")
done < "$package_file"
(( ${#packages[@]} > 0 )) || abort "No packages listed in $package_file."

ubuntu_user_args=()
if (( wsl )); then
    printf 'WSL detected. Skipping Obsidian, IntelliJ IDEA, and PyCharm.\n'
elif [[ "$distribution" == ubuntu ]]; then
    packages+=(snapd)
    ubuntu_snaps=(intellij-idea pycharm)
    if [[ "$(uname -m)" == aarch64 ]]; then
        packages+=(libfuse2t64)
        ubuntu_user_args+=(--obsidian-appimage)
    else
        ubuntu_snaps+=(obsidian)
    fi
else
    packages+=(obsidian intellij-idea-oss pycharm-community-edition)
fi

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
else
    add_missing_command_package runuser util-linux
    add_missing_command_package env coreutils
fi
add_missing_command_package getent "$getent_package"
add_missing_command_package zsh zsh
add_missing_command_package git git
add_missing_command_package grep grep
add_missing_command_package mkdir coreutils
if [[ "$login_shell" != */zsh ]]; then
    if [[ "$account_exists" != no ]]; then
        add_missing_command_package chsh "$chsh_package"
    fi
    if (( EUID == 0 )) && [[ "$account_exists" != yes ]]; then
        add_missing_command_package useradd "$useradd_package"
    fi
fi
add_missing_command_package fc-cache fontconfig
if (( clone_repos )); then
    add_missing_command_package ssh "$ssh_package"
fi

if [[ "$distribution" == ubuntu ]]; then
    run_admin "$package_manager" update
    run_admin apt-get install -- ca-certificates curl
    # APT accepts the vendor's ASCII-armored public key directly.
    run_admin install -d -m 0755 /etc/apt/keyrings
    if (( dry_run )); then
        printf '  Configure the signed Adoptium APT repository for %s.\n' "$VERSION_CODENAME"
    else
        (
            key=$(mktemp)
            trap 'rm -f -- "$key"' EXIT
            curl -fsSL https://packages.adoptium.net/artifactory/api/gpg/key/public -o "$key"
            run_admin install -m 0644 "$key" /etc/apt/keyrings/adoptium.asc
            printf 'deb [signed-by=/etc/apt/keyrings/adoptium.asc] https://packages.adoptium.net/artifactory/deb %s main\n' "$VERSION_CODENAME" |
                run_admin tee /etc/apt/sources.list.d/adoptium.list >/dev/null
        )
    fi
    run_admin apt-get update
    run_admin "$package_manager" install -- "${packages[@]}"
    if (( ! dry_run )); then
        jdk_home="/usr/lib/jvm/temurin-21-jdk-$(dpkg --print-architecture)"
    fi
else
    # Install the Java provider before resolving Maven and Gradle dependencies.
    run_admin pacman -Syu --needed -- base-devel git
    if (( dry_run )); then
        printf '  Build jdk21-temurin as an unprivileged user and install it with pacman if missing.\n'
    elif ! pacman -Q jdk21-temurin >/dev/null 2>&1; then
        (
            build_dir=$(mktemp -d /tmp/bootstrap-temurin.XXXXXXXX)
            trap 'rm -rf -- "$build_dir"' EXIT
            builder=()
            if (( EUID == 0 )); then
                chown nobody "$build_dir"
                builder=(runuser -u nobody --)
            fi
            cd "$build_dir"
            "${builder[@]}" git clone --depth 1 https://aur.archlinux.org/jdk21-temurin.git package
            cd package
            # This package repackages upstream binaries. pacman -U resolves runtime dependencies.
            "${builder[@]}" env HOME="$build_dir" makepkg --nodeps
            run_admin pacman -U --needed -- ./jdk21-temurin-*.pkg.tar.*
        )
    fi
    run_admin pacman -S --needed -- "${packages[@]}"
    jdk_home=/usr/lib/jvm/java-21-temurin
fi

if (( ! dry_run )); then
    grep -Fxq 'IMPLEMENTOR="Eclipse Adoptium"' "$jdk_home/release" &&
        [[ "$("$jdk_home/bin/javac" -version)" =~ ^javac\ 21([.]|$) ]] ||
        abort "Expected Eclipse Temurin JDK 21 in $jdk_home."
fi

if (( ! dry_run )); then
    required=(getent zsh git fc-cache grep mkdir python3 rustc cargo rustfmt cargo-clippy go node npm tsc javac mvn
        aria2c aws fzf jq nvim poetry rg sd which)
    if [[ "$distribution" == ubuntu ]]; then
        required+=(fdfind pipx curl sha256sum unzip)
        if (( ! wsl )); then
            required+=(snap)
        fi
    else
        required+=(uv gradle codex fd yq kubectl ruff)
    fi
    if (( EUID != 0 )); then
        required+=(id)
    else
        required+=(runuser env)
    fi
    if (( clone_repos )); then
        required+=(ssh)
    fi
    require_commands "${required[@]}"
    read_login_shell
fi

if [[ "$login_shell" == */zsh ]]; then
    printf '%s already uses zsh as the login shell.\n' "$username"
elif (( dry_run )); then
    if (( EUID == 0 )) && [[ "$account_exists" != yes ]]; then
        printf '  Create %s with a home directory if needed and set its login shell to zsh.\n' "$username"
    else
        printf '  Set the login shell for %s to the installed, registered zsh.\n' "$username"
    fi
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
    if [[ "$account_exists" == no ]]; then
        require_commands useradd
        run_admin useradd -m -s "$zsh_path" -- "$username"
    else
        require_commands chsh
        run_admin chsh -s "$zsh_path" "$username"
    fi
    read_login_shell
    [[ "$login_shell" == "$zsh_path" ]] || abort "The login shell did not change for $username."
    printf 'Log out and back in to start using zsh.\n'
fi

if (( dry_run )); then
    printf '  Install and configure Oh My Zsh for %s.\n' "$username"
elif (( EUID == 0 )); then
    # The downloaded snapshot can be readable only by root.
    runuser -u "$username" -- env -u BASH_ENV -u ZDOTDIR -u ZSH /bin/bash -s \
        < "$oh_my_zsh_setup"
else
    /bin/bash "$oh_my_zsh_setup"
fi

if [[ "$distribution" == ubuntu ]]; then
    if (( dry_run )); then
        printf '  Install uv, Ruff, Codex, yq v4, kubectl, and a Java 21-compatible Gradle for %s if needed.\n' "$username"
        if (( ${#ubuntu_user_args[@]} )); then
            printf '  Install the official ARM64 Obsidian AppImage for %s if needed.\n' "$username"
        fi
    elif (( EUID == 0 )); then
        runuser -u "$username" -- env -u BASH_ENV -u PIPX_HOME -u PIPX_BIN_DIR -u XDG_DATA_HOME \
            /bin/bash -s -- "${ubuntu_user_args[@]}" \
            < "$platform_dir/setup-ubuntu-dev-tools.sh"
    else
        /bin/bash "$platform_dir/setup-ubuntu-dev-tools.sh" "${ubuntu_user_args[@]}"
    fi
    if (( ! wsl )); then
        for app in "${ubuntu_snaps[@]}"; do
            if (( dry_run )) || ! snap list "$app" >/dev/null 2>&1; then
                run_admin snap install "$app" --classic
            fi
        done
    fi
fi

if (( clone_repos )); then
    git_dir="$HOME/git"
    run mkdir -p "$git_dir"
    while IFS= read -r repo || [[ -n "$repo" ]]; do
        [[ -z "$repo" || "$repo" == \#* ]] && continue
        [[ "$repo" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]] || abort "Invalid repository name: $repo"
        destination="$git_dir/$repo"
        if [[ -e "$destination" || -L "$destination" ]]; then
            if [[ "$repo" != dotfiles ]]; then
                printf 'Keeping existing path %s.\n' "$destination"
                continue
            fi
            if (( ! dry_run )); then
                [[ -e "$destination/.git" ]] || abort "Expected a Git checkout at $destination."
                origin=$(git -C "$destination" remote get-url origin)
                case "$origin" in
                    git@github.com:gaopal/dotfiles|git@github.com:gaopal/dotfiles.git|\
                    https://github.com/gaopal/dotfiles|https://github.com/gaopal/dotfiles.git|\
                    ssh://git@github.com/gaopal/dotfiles|ssh://git@github.com/gaopal/dotfiles.git) ;;
                    *) abort "The checkout at $destination has a different origin." ;;
                esac
                branch=$(git -C "$destination" branch --show-current)
                changes=$(git -C "$destination" status --porcelain)
                [[ "$branch" == main && -z "$changes" ]] || abort "Use a clean main checkout at $destination."
            fi
            run git -C "$destination" fetch origin main
            run git -C "$destination" merge --ff-only FETCH_HEAD
            if (( ! dry_run )); then
                local_commit=$(git -C "$destination" rev-parse HEAD)
                remote_commit=$(git -C "$destination" rev-parse FETCH_HEAD)
                [[ "$local_commit" == "$remote_commit" ]] || abort "Use a clean checkout of origin/main at $destination."
            fi
        elif [[ "$repo" == dotfiles ]]; then
            run git clone --branch main --single-branch "git@github.com:gaopal/$repo.git" "$destination"
        else
            run git clone "git@github.com:gaopal/$repo.git" "$destination"
        fi
        if [[ "$repo" == dotfiles ]]; then
            run bash "$destination/install.sh" --fonts-only
        fi
    done < "$platform_dir/github-repos.txt"
elif (( dry_run )); then
    printf '  Temporarily clone gaopal/dotfiles (main) over HTTPS and run install.sh --fonts-only for %s.\n' "$username"
else
    font_runner=()
    if (( EUID == 0 )); then
        font_runner=(runuser -u "$username" -- env -u BASH_ENV -u XDG_DATA_HOME -u XDG_CACHE_HOME)
    fi
    "${font_runner[@]}" /bin/bash -s <<'FONTS'
set -euo pipefail
checkout=$(mktemp -d /tmp/bootstrap-fonts.XXXXXXXX)
trap 'rm -rf -- "$checkout"' EXIT
git clone --depth 1 --branch main https://github.com/gaopal/dotfiles.git "$checkout"
bash "$checkout/install.sh" --fonts-only
FONTS
fi
