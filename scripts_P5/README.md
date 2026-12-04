# Scripts du pilier 5

Les scripts s'executent sur Debian 12 / Ubuntu Server avec les droits root. Ils utilisent `configurations_P5/` et `monitoring/` dans le dossier parent : copiez (ou clonez) le depot complet sur chaque VM.

## Preparation

- Creez la VM `monitoring` dans le reseau de gestion avec l'adresse statique `192.168.99.20/24`, passerelle `192.168.99.1`, DNS `192.168.20.2`. Elle a besoin d'un acces Internet (NAT de la passerelle) pour telecharger Docker et les images.
- Appliquez la nouvelle version de `configurations_P1/nftables.conf` sur la passerelle (`scripts_P1/02-configure-firewall.sh`) et de la zone DNS (`scripts_P1/05-configure-bind9.sh`) : elles contiennent les regles et l'enregistrement de la VM monitoring.
- Sur la VM web (pilier 3), ajoutez `METRICS_BIND=192.168.10.20` dans `.env` puis relancez `docker compose up -d`.

## Ordre et machines

1. `01-install-node-exporter.sh` — **chaque VM** (gateway, bastion, ns1, ldap, files, web, monitoring); installe node_exporter, lisible seulement par `192.168.99.20` et localhost.
2. `02-install-docker.sh` — VM monitoring; installe Docker Engine et `docker compose` depuis le depot officiel.
3. `03-deploy-monitoring.sh` — VM monitoring; demande le mot de passe administrateur Grafana (cree `monitoring/.env`), demarre la pile et affiche l'etat des cibles.

Les cibles d'une VM pas encore installee apparaissent `down` : c'est normal, elles passent `up` des que node_exporter y est installe. Voir `pilier5.md` pour les details et les tests.
