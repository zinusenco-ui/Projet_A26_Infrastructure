#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command ip

config="${CONFIG_DIR}/dhcpd.conf"
interfaces_config="${CONFIG_DIR}/isc-dhcp-server"
if grep -Eqi '00:11:22:33:44:(55|66)' "${config}"; then
    echo "Replace the example MAC addresses in configurations/dhcpd.conf with the actual device MAC addresses." >&2
    exit 1
fi

interface="$(sed -n 's/^INTERFACESv4="\([^"]*\)".*/\1/p' "${interfaces_config}")"
if [[ -z "${interface}" ]] || ! ip link show dev "${interface}" >/dev/null 2>&1; then
    echo "Set INTERFACESv4 in configurations/isc-dhcp-server to the server's LAN interface." >&2
    exit 1
fi

install_packages isc-dhcp-server
require_command dhcpd
dhcpd -t -cf "${config}"
install_config "${config}" /etc/dhcp/dhcpd.conf 0644
install_config "${interfaces_config}" /etc/default/isc-dhcp-server 0644
systemctl enable isc-dhcp-server
systemctl restart isc-dhcp-server
systemctl --no-pager --full status isc-dhcp-server
