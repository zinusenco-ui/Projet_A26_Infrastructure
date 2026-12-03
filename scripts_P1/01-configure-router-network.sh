#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command sysctl

echo "Applying the router's static network configuration may interrupt remote access."
echo "Run this step from a console or other out-of-band management connection."
read -r -p "Continue? [y/N] " answer
if [[ ! "${answer}" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 1
fi

if command -v netplan >/dev/null 2>&1; then
    network_backend="netplan"
elif command -v ifup >/dev/null 2>&1; then
    network_backend="ifupdown"
else
    echo "Neither Netplan nor ifupdown was found; install one and rerun this script." >&2
    exit 1
fi

install_config "${CONFIG_DIR}/99-pilier1-router.conf" \
    /etc/sysctl.d/99-pilier1-router.conf 0644

sysctl --system
if [[ "${network_backend}" == "netplan" ]]; then
    install_config "${CONFIG_DIR}/00-installer-config.yaml" \
        /etc/netplan/00-installer-config.yaml 0600
    netplan generate
    netplan apply
else
    install_config "${CONFIG_DIR}/interfaces" /etc/network/interfaces 0644
    systemctl restart networking
fi
echo "Router network and IPv4 forwarding configured."
