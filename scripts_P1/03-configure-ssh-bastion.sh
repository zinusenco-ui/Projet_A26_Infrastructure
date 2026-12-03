#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command sshd
require_command getent

config="${CONFIG_DIR}/sshd-hardening.conf"
target="/etc/ssh/sshd_config.d/99-hardening.conf"
admin_user="$(awk '$1 == "AllowUsers" { print $2; exit }' "${config}")"
if [[ -z "${admin_user}" ]] || ! getent passwd "${admin_user}" >/dev/null; then
    echo "Set AllowUsers in configurations/sshd-hardening.conf to an existing account before continuing." >&2
    exit 1
fi

echo "This disables password login and changes SSH to port 2222."
echo "Verify the authorized key and firewall access before restarting SSH."
read -r -p "Continue? [y/N] " answer
if [[ ! "${answer}" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 1
fi

install -d -m 0755 "$(dirname -- "${target}")"
backup=""
if [[ -e "${target}" ]]; then
    backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
    cp -a -- "${target}" "${backup}"
    echo "Backup created: ${backup}"
fi
install -m 0644 "${config}" "${target}"
if ! sshd -t; then
    if [[ -n "${backup}" ]]; then
        cp -a -- "${backup}" "${target}"
    else
        rm -f -- "${target}"
    fi
    echo "OpenSSH rejected the configuration; the previous file was restored." >&2
    exit 1
fi
if ! systemctl restart ssh; then
    if [[ -n "${backup}" ]]; then
        cp -a -- "${backup}" "${target}"
    else
        rm -f -- "${target}"
    fi
    if ! systemctl restart ssh; then
        echo "Warning: SSH did not restart with the restored configuration; investigate the ssh service immediately." >&2
    fi
    echo "SSH restart failed; the previous configuration was restored." >&2
    exit 1
fi
echo "SSH hardening configured. Verify a new key-based login before closing this session."
