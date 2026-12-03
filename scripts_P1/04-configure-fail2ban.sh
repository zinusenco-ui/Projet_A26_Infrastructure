#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
install_packages fail2ban
install_config "${CONFIG_DIR}/jail.local" /etc/fail2ban/jail.local 0644
systemctl enable --now fail2ban
systemctl restart fail2ban
fail2ban-client status
