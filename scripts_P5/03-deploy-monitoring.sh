#!/usr/bin/env bash
# Pilier 5 - A executer sur la VM monitoring (192.168.99.20) apres 02-install-docker.sh
# Demarre Prometheus, Alertmanager, Blackbox exporter et Grafana (monitoring/docker-compose.yml).
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command docker
require_command curl

ENV_FILE="${MONITORING_DIR}/.env"

# Mot de passe administrateur Grafana (fichier .env non versionne)
if [[ ! -s "${ENV_FILE}" ]]; then
    read -r -s -p "Grafana admin password (min. 8 characters): " GRAFANA_PASSWORD
    echo
    if [[ "${#GRAFANA_PASSWORD}" -lt 8 ]]; then
        echo "Password too short." >&2
        exit 1
    fi
    umask 077
    printf 'GRAFANA_ADMIN_PASSWORD=%s\n' "${GRAFANA_PASSWORD}" > "${ENV_FILE}"
    echo "Created ${ENV_FILE} (mode 600)."
fi

cd "${MONITORING_DIR}"
docker compose pull
docker compose up -d

# Verifications
check() {
    local name="$1" url="$2"
    for _ in $(seq 1 30); do
        if curl -fsS "${url}" >/dev/null 2>&1; then
            echo "OK  ${name} (${url})"
            return 0
        fi
        sleep 2
    done
    echo "ERR ${name} does not answer (${url}). See: docker compose -f ${MONITORING_DIR}/docker-compose.yml logs" >&2
    return 1
}

check "Prometheus"   "http://127.0.0.1:9090/-/ready"
check "Alertmanager" "http://127.0.0.1:9093/-/ready"
check "Grafana"      "http://127.0.0.1:3000/api/health"

echo
echo "Targets status:"
sleep 20   # laisser passer un premier cycle de collecte
curl -fsS http://127.0.0.1:9090/api/v1/targets | python3 -c '
import json, sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    print("  {:<5} {:<12} {}".format(t["health"], t["labels"]["job"], t["scrapeUrl"]))
' || echo "  (open http://192.168.99.20:9090/targets)"
