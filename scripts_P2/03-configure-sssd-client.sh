#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command scp
install_packages sssd sssd-ldap libpam-sss libnss-sss ldap-utils

read -r -p "LDAP administrator SSH account: " ldap_admin
if [[ -z "${ldap_admin}" || ! "${ldap_admin}" =~ ^[a-z_][a-z0-9_-]*\$?$ ]]; then
    echo "Enter a valid Unix account name." >&2
    exit 1
fi

install -d -m 0755 /etc/ssl/certs
scp "${ldap_admin}@192.168.20.3:/etc/ldap/ssl/ldap.crt" /etc/ssl/certs/edutech-ldap.crt
chmod 0644 /etc/ssl/certs/edutech-ldap.crt
install_config "${CONFIG_DIR}/sssd.conf" /etc/sssd/sssd.conf 0600
chown root:root /etc/sssd/sssd.conf

pam-auth-update --enable mkhomedir
systemctl enable sssd
systemctl restart sssd
echo "SSSD configured. Test with: getent passwd m.curie"
