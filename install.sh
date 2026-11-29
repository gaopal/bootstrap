#!/usr/bin/env bash
set -euo pipefail

if [[ $# == 1 && ( "$1" == -h || "$1" == --help ) ]]; then
    printf '%s\n' \
        'Usage: bash install.sh' \
        'Linux options: --dry-run, --clone-repos' \
        'Native Windows: run install-windows.ps1 in PowerShell'
    exit 0
fi

require_commands() {
    local command_name missing=
    for command_name in "$@"; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            missing+=" $command_name"
        fi
    done
    if [[ -n "$missing" ]]; then
        printf 'Missing bootstrap commands:%s\n' "$missing" >&2
        exit 1
    fi
}

require_commands uname bash
kernel=$(uname -s)

case "$kernel" in
    Darwin) installer=platforms/macos/install.sh ;;
    Linux) installer=platforms/linux/install.sh ;;
    MINGW*|MSYS*|CYGWIN*)
        printf '%s\n' 'On native Windows, run install-windows.ps1 in PowerShell.' >&2
        exit 1
        ;;
    *)
        printf 'Unsupported operating system: %s\n' "$kernel" >&2
        exit 1
        ;;
esac

script=${BASH_SOURCE[0]:-}
if [[ -n "$script" ]]; then
    require_commands dirname
    root=$(cd -- "$(dirname -- "$script")" && pwd)
    exec bash "$root/$installer" "$@"
fi

download_commands=(curl tar mktemp rm)
if [[ "$kernel" == Darwin ]]; then
    download_commands+=(mkdir)
fi
require_commands "${download_commands[@]}"

snapshot=
keep_snapshot=0
cleanup() {
    if [[ -n "$snapshot" ]] && (( ! keep_snapshot )); then
        rm -rf -- "$snapshot"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ "$kernel" == Darwin ]]; then
    cache="$HOME/Library/Application Support/gaopal-bootstrap"
    mkdir -p -- "$cache"
    snapshot=$(mktemp -d "$cache/main.XXXXXXXX")
else
    snapshot=$(mktemp -d "${TMPDIR:-/tmp}/gaopal-bootstrap.XXXXXXXX")
fi

archive="$snapshot/main.tar.gz"
curl -fsSL --output "$archive" \
    https://github.com/gaopal/bootstrap/archive/refs/heads/main.tar.gz
tar -xzf "$archive" -C "$snapshot" --strip-components=1
rm -- "$archive"
if [[ ! -f "$snapshot/$installer" ]]; then
    printf 'The downloaded main archive is missing %s.\n' "$installer" >&2
    exit 1
fi

# Firefox profiles can link back to files in the macOS snapshot.
if [[ "$kernel" == Darwin ]]; then
    keep_snapshot=1
fi
bash "$snapshot/$installer" "$@"
