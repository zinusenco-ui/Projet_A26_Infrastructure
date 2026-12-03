#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
install_packages bind9 bind9-utils

install_config "${CONFIG_DIR}/named.conf.options" /etc/bind/named.conf.options 0644
install_config "${CONFIG_DIR}/named.conf.local" /etc/bind/named.conf.local 0644
install_config "${CONFIG_DIR}/db.edutech.local" /etc/bind/zones/db.edutech.local 0640
install_config "${CONFIG_DIR}/db.192.168.20" /etc/bind/zones/db.192.168.20 0640
chown root:bind /etc/bind/zones/db.edutech.local /etc/bind/zones/db.192.168.20

named-checkconf
named-checkzone edutech.local /etc/bind/zones/db.edutech.local
named-checkzone 20.168.192.in-addr.arpa /etc/bind/zones/db.192.168.20
systemctl enable bind9
systemctl restart bind9
echo "BIND9 configured. Test with: dig @192.168.20.2 bastion.edutech.local +short"
