#!/usr/bin/env bash
# Pilier 5 - A executer sur la VM monitoring (et plus tard sur la VM web du pilier 3)
# Installe Docker Engine + le plugin "docker compose" depuis le depot officiel Docker.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root

if docker compose version >/dev/null 2>&1; then
    echo "Docker and docker compose are already installed: $(docker compose version)"
    exit 0
fi

# shellcheck disable=SC1091
. /etc/os-release
case "${ID}" in
    debian|ubuntu) ;;
    *) echo "Unsupported distribution: ${ID} (Debian or Ubuntu expected)." >&2; exit 1 ;;
esac

install_packages ca-certificates curl gnupg

install -d -m 0755 /etc/apt/keyrings
curl -fsSL "https://download.docker.com/linux/${ID}/gpg" -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/${ID} ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list

install_packages docker-ce docker-ce-cli containerd.io docker-compose-plugin
systemctl enable --now docker

docker compose version
echo "Docker installed. Optional: usermod -aG docker <user> (then log out and back in)."
