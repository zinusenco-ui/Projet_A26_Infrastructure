# Projet A26 - Infrastructure informatique

## Description

Projet de conception et de deploiement d'une infrastructure informatique pour l'organisation fictive EduTech (`edutech.local`).

## Technologies

- Debian 12 / Ubuntu Server (nftables, BIND9, ISC DHCP, OpenSSH, Fail2ban)
- OpenLDAP, SSSD/PAM, Samba, CUPS
- Docker / Docker Compose
- Nginx (reverse proxy HTTPS)
- Node.js (API backend)
- PostgreSQL 16
- OpenSSL (sauvegardes chiffrees AES-256)
- Prometheus / Node Exporter / Grafana
- Git / GitHub

## Architecture

Infrastructure basee sur une architecture multi-tiers conteneurisee :

```
Client --HTTPS--> nginx (8443) --> frontend (nginx statique)
                               \--> backend (Node.js :3000) --> database (PostgreSQL, reseau interne)
backup (cron) --> database : pg_dump chiffre chaque nuit
prometheus <-- node-exporter ; grafana --> prometheus (accessibles en local seulement)
```

## Piliers du projet

1. Infrastructure reseau et services - [`pilier1.md`](pilier1.md), `configurations_P1/`, `scripts_P1/`
2. Gestion des identites et des donnees - [`pilier2.md`](pilier2.md), `configurations_P2/`, `scripts_P2/`
3. Conteneurisation et reverse proxy - `docker-compose.yml`, `nginx/`, `frontend/`, `backend/`, `database/`
4. Automatisation et sauvegardes - `backups/`
5. Observabilite et surveillance - `monitoring/`

## Demarrage rapide

```bash
# Creer le fichier .env (non versionne) contenant DB_PASSWORD=...
# Creer backups/secrets/backup_passphrase.txt (non versionne)
docker compose up -d --build
```

- Portail : https://localhost:8443
- Prometheus : http://127.0.0.1:9090
- Grafana : http://127.0.0.1:3001
