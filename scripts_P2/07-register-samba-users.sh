#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script as root (for example: sudo $0)." >&2
    exit 1
fi

if ! command -v smbpasswd >/dev/null 2>&1; then
    echo "Install Samba before adding Samba users." >&2
    exit 1
fi

for user in j.dupont m.curie l.skywalker; do
    if ! getent passwd "${user}" >/dev/null; then
        echo "LDAP user ${user} is not available through NSS/SSSD. Configure SSSD first." >&2
        exit 1
    fi
    echo "Set the Samba password for ${user} (it may be synchronized manually with LDAP)."
    smbpasswd -a "${user}"
done
