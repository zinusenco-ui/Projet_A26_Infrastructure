#!/usr/bin/env bash
# Pilier 5 - A executer sur CHAQUE VM (gateway, bastion, ns1, ldap, files, web, monitoring)
# Installe node_exporter (port 9100), lisible uniquement par 192.168.99.20 et localhost.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
install_packages prometheus-node-exporter curl

install_config "${CONFIG_DIR}/node-exporter-access.conf" \
    /etc/systemd/system/prometheus-node-exporter.service.d/access.conf 0644

systemctl daemon-reload
systemctl enable prometheus-node-exporter
systemctl restart prometheus-node-exporter

# Verification locale
for _ in $(seq 1 10); do
    if curl -fsS http://127.0.0.1:9100/metrics 2>/dev/null | grep -q '^node_boot_time_seconds'; then
        echo "node_exporter OK on $(hostname) (port 9100, restricted to 192.168.99.20)."
        exit 0
    fi
    sleep 1
done

echo "node_exporter does not answer on 127.0.0.1:9100. Check: journalctl -u prometheus-node-exporter" >&2
exit 1
