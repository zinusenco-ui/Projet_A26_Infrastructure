#!/usr/bin/env bash
set -Eeuo pipefail

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Required command not found: $1" >&2
        exit 1
    fi
}

require_command ssh-keygen
require_command ssh-copy-id

key_file="${HOME}/.ssh/id_ed25519"
if [[ ! -f "${key_file}" ]]; then
    install -d -m 0700 "${HOME}/.ssh"
    ssh-keygen -t ed25519 -C "admin@edutech.local" -f "${key_file}"
else
    echo "Using existing key: ${key_file}"
fi

read -r -p "Bastion account name: " admin_user
read -r -p "Bastion address [192.168.99.10]: " bastion_host
bastion_host="${bastion_host:-192.168.99.10}"
if [[ -z "${admin_user}" || ! "${admin_user}" =~ ^[a-z_][a-z0-9_-]*\$?$ ]]; then
    echo "Enter a valid Unix account name." >&2
    exit 1
fi

ssh-copy-id -i "${key_file}.pub" "${admin_user}@${bastion_host}"
