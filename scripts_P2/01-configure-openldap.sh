#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
install_packages slapd ldap-utils openssl

echo "Configure the LDAP domain as edutech.local and set a strong LDAP admin password."
dpkg-reconfigure slapd

install -d -o root -g openldap -m 0755 /etc/ldap/ssl
openssl req -new -x509 -nodes \
    -out /etc/ldap/ssl/ldap.crt \
    -keyout /etc/ldap/ssl/ldap.key \
    -days 3650 \
    -subj "/C=CA/ST=Quebec/L=Montreal/O=EduTech/CN=ldap.edutech.local" \
    -addext "subjectAltName=DNS:ldap.edutech.local,IP:192.168.20.3"
chown root:root /etc/ldap/ssl/ldap.crt
chown openldap:openldap /etc/ldap/ssl/ldap.key
chmod 0644 /etc/ldap/ssl/ldap.crt
chmod 0600 /etc/ldap/ssl/ldap.key

ldapmodify -Y EXTERNAL -H ldapi:/// -f "${CONFIG_DIR}/tls.ldif"
if grep -q '^SLAPD_SERVICES=' /etc/default/slapd; then
    sed -i 's|^SLAPD_SERVICES=.*|SLAPD_SERVICES="ldap:/// ldaps:/// ldapi:///"|' /etc/default/slapd
else
    printf '\nSLAPD_SERVICES="ldap:/// ldaps:/// ldapi:///"\n' >> /etc/default/slapd
fi

systemctl enable slapd
systemctl restart slapd
echo "OpenLDAP TLS configured. Verify with: openssl s_client -connect ldap.edutech.local:636 -servername ldap.edutech.local"
