#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
echo "The firewall policy replaces the active nftables ruleset and can interrupt access."
echo "Confirm that interface names and management access in configurations/nftables.conf are correct."
read -r -p "Continue? [y/N] " answer
if [[ ! "${answer}" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 1
fi

install_packages nftables
require_command nft
nft -c -f "${CONFIG_DIR}/nftables.conf"
install_config "${CONFIG_DIR}/nftables.conf" /etc/nftables.conf 0644
systemctl enable nftables
systemctl restart nftables
nft list ruleset
