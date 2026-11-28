#!/usr/bin/env bash
set -euo pipefail

if [[ $# == 1 && ( "$1" == -h || "$1" == --help ) ]]; then
    printf '%s\n' \
        'Usage: bash install.sh' \
        'Linux options: --dry-run, --clone-repos'
    exit 0
fi

script=${BASH_SOURCE[0]:-}
if [[ -z "$script" ]]; then
    printf 'Run bash install.sh from a checkout of this repository.\n' >&2
    exit 1
fi

root=$(cd -- "$(dirname -- "$script")" && pwd)
kernel=$(uname -s)

case "$kernel" in
    Darwin) exec bash "$root/install-macos.sh" "$@" ;;
    Linux) exec bash "$root/install-linux.sh" "$@" ;;
    *)
        printf 'Unsupported operating system: %s\n' "$kernel" >&2
        exit 1
        ;;
esac
