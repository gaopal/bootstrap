#!/usr/bin/env bash
set -euo pipefail

if (( EUID == 0 )); then
    printf 'Install Ubuntu user tools as the target user.\n' >&2
    exit 1
fi

local_bin=${PIPX_BIN_DIR:-$HOME/.local/bin}
user_data=${XDG_DATA_HOME:-$HOME/.local/share}
original_path=$PATH
export PATH="$local_bin:$PATH"

for tool in uv ruff; do
    if ! command -v "$tool" >/dev/null; then
        pipx install "$tool"
    fi
done

if ! command -v codex >/dev/null; then
    npm_prefix="$user_data/bootstrap/npm"
    mkdir -p -- "$local_bin"
    npm install --global --prefix "$npm_prefix" @openai/codex
    ln -sT -- "$npm_prefix/bin/codex" "$local_bin/codex"
fi

install_verified_binary() (
    local name=$1 url=$2 checksum=$3 download
    if [[ ! "$checksum" =~ ^[[:xdigit:]]{64}$ ]]; then
        printf 'Invalid SHA-256 checksum for %s.\n' "$name" >&2
        exit 1
    fi
    mkdir -p -- "$local_bin"
    download=$(mktemp "$local_bin/.$name.XXXXXXXX")
    trap 'rm -f -- "$download"' EXIT
    curl -fsSL --output "$download" "$url"
    if ! printf '%s  %s\n' "$checksum" "$download" | sha256sum --check --status; then
        printf 'Checksum verification failed for %s.\n' "$name" >&2
        exit 1
    fi
    chmod 755 -- "$download"
    ln -T -- "$download" "$local_bin/$name"
)

case "$(uname -m)" in
    x86_64)
        arch=amd64
        yq_checksum=129534601871538efe0ba4c5e62a34fb1d5f469bcb975c4fddeb467d82974973
        ;;
    aarch64)
        arch=arm64
        yq_checksum=89f69310b61b68d1245065a1241d1fc843f7a36cd6103ffd77ad987613bd1b67
        ;;
    *)
        printf 'Ubuntu user tool downloads require amd64 or arm64.\n' >&2
        exit 1
        ;;
esac

if [[ "$(yq --version 2>/dev/null || true)" != *mikefarah/yq* ]]; then
    install_verified_binary yq \
        "https://github.com/mikefarah/yq/releases/download/v4.54.3/yq_linux_$arch" "$yq_checksum"
fi
if ! command -v kubectl >/dev/null; then
    kubectl_version=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
    [[ "$kubectl_version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
        printf 'Invalid stable kubectl release version.\n' >&2
        exit 1
    }
    kubectl_url="https://dl.k8s.io/release/$kubectl_version/bin/linux/$arch/kubectl"
    kubectl_checksum=$(curl -fsSL "$kubectl_url.sha256")
    install_verified_binary kubectl "$kubectl_url" "$kubectl_checksum"
fi
if [[ "${1:-}" == --obsidian-appimage ]] && ! command -v obsidian >/dev/null; then
    install_verified_binary obsidian \
        https://github.com/obsidianmd/obsidian-releases/releases/download/v1.15.1/Obsidian-1.15.1-arm64.AppImage \
        2a0c0cae8329c708035c8aff905ba6bdec4153be300657cccb5a94ff0bbba898
fi

supports_java_21() {
    local version
    version=$("$1" --version 2>/dev/null) || return 1
    [[ "$version" =~ (^|$'\n')Gradle[[:blank:]]+([0-9]+)\.([0-9]+) ]] || return 1
    (( BASH_REMATCH[2] > 8 || (BASH_REMATCH[2] == 8 && BASH_REMATCH[3] >= 5) ))
}

# Ubuntu 26.04 packages Gradle 4.4, which predates Java 21 support.
if ! supports_java_21 gradle && ! supports_java_21 "$local_bin/gradle"; then
    if [[ -e "$local_bin/gradle" || -L "$local_bin/gradle" ]]; then
        printf 'An incompatible Gradle already exists at %s.\n' "$local_bin/gradle" >&2
        exit 1
    fi
    version=9.2.1
    checksum=72f44c9f8ebcb1af43838f45ee5c4aa9c5444898b3468ab3f4af7b6076c5bc3f
    store="$user_data/gradle"
    distribution="$store/gradle-$version"
    mkdir -p -- "$store" "$local_bin"
    if [[ ! -x "$distribution/bin/gradle" ]]; then
        if [[ -e "$distribution" || -L "$distribution" ]]; then
            printf 'Cannot reuse the incomplete Gradle installation at %s.\n' "$distribution" >&2
            exit 1
        fi
        work=$(mktemp -d "$store/download.XXXXXXXX")
        trap 'rm -rf -- "$work"' EXIT
        curl -fsSL --output "$work/gradle.zip" "https://downloads.gradle.org/distributions/gradle-$version-bin.zip"
        if ! printf '%s  %s\n' "$checksum" "$work/gradle.zip" | sha256sum --check --status; then
            printf 'Gradle archive checksum verification failed.\n' >&2
            exit 1
        fi
        unzip -q "$work/gradle.zip" -d "$work"
        test -x "$work/gradle-$version/bin/gradle"
        mv -T -- "$work/gradle-$version" "$distribution"
    fi
    ln -sT -- "$distribution/bin/gradle" "$local_bin/gradle"
fi

uv --version
ruff --version
codex --version
yq --version
kubectl version --client
if ! supports_java_21 gradle; then
    printf 'Gradle 8.5 or newer is required to run with Java 21.\n' >&2
    exit 1
fi
for tool in uv ruff codex yq kubectl gradle obsidian; do
    if [[ -x "$local_bin/$tool" ]]; then
        PATH="$original_path" pipx ensurepath --prepend
        break
    fi
done
