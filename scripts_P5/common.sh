#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${PROJECT_ROOT}/configurations_P5"
MONITORING_DIR="${PROJECT_ROOT}/monitoring"

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo "Run this script as root (for example: sudo $0)." >&2
        exit 1
    fi
}

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Required command not found: $1" >&2
        exit 1
    fi
}

install_config() {
    local source="$1"
    local target="$2"
    local mode="${3:-0644}"
    local backup

    if [[ ! -f "${source}" ]]; then
        echo "Configuration file not found: ${source}" >&2
        exit 1
    fi

    install -d -m 0755 "$(dirname -- "${target}")"
    if [[ -e "${target}" ]]; then
        backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        cp -a -- "${target}" "${backup}"
        echo "Backup created: ${backup}"
    fi
    install -m "${mode}" -- "${source}" "${target}"
}

install_packages() {
    require_command apt-get
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@"
}
