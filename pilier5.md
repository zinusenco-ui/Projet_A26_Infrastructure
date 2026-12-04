# Pilier 5 : Observabilité et Supervision de l'Infrastructure

Ce document décrit la supervision centralisée de l'infrastructure EduTech : **Prometheus** collecte les métriques de toutes les VMs et du portail, **Blackbox Exporter** teste activement chaque service, **Alertmanager** regroupe et diffuse les alertes, et **Grafana** présente un tableau de bord unique.

## Architecture de supervision

* **Serveur de supervision** : VM `monitoring` — `192.168.99.20` (`monitoring.edutech.local`), réseau de gestion
* **Pile logicielle** (Docker Compose, dossier `monitoring/`) : Prometheus 3.2, Alertmanager 0.28, Blackbox Exporter 0.25, Grafana 11.4
* **Agents** : `prometheus-node-exporter` (paquet Debian) sur **chaque** VM, port `9100`
* **Portail** (VM web `192.168.10.20`) : exporteurs nginx (`9113`), PostgreSQL (`9187`) et métriques de l'API (`9300`)

```
                       Réseau de gestion 192.168.99.0/24
  ┌────────────────────────────────────────────────────────────────┐
  │  VM monitoring 192.168.99.20                                   │
  │  Prometheus ──► Alertmanager      Grafana ──► Prometheus       │
  │      │   └────► Blackbox (sondes ICMP/DNS/SSH/TLS/TCP/HTTPS)   │
  └──────┼─────────────────────────────────────────────────────────┘
         │ (via la passerelle, règles nftables dédiées)
         ├──► gateway 192.168.99.1:9100      ├──► bastion 192.168.99.10:9100 / :2222
         ├──► ns1   192.168.20.2:9100 / :53   ├──► ldap  192.168.20.3:9100 / :636
         ├──► files 192.168.20.10:9100 / :445, :631
         └──► web   192.168.10.20:9100, :9113, :9187, :9300, :443
```

### Ce qui est supervisé

| Élément | Source | Métriques / contrôle |
|---|---|---|
| Toutes les VMs | node_exporter | CPU, RAM, disque, réseau, redémarrages |
| DNS (BIND9) | sonde DNS | `ldap.edutech.local` doit résoudre vers `192.168.20.3` |
| Bastion SSH | sonde TCP | bannière `SSH-2.0` sur le port 2222 |
| Annuaire LDAP | sonde TLS | poignée de main LDAPS (636) + date d'expiration du certificat |
| Samba / CUPS | sonde TCP | ports 445 et 631 ouverts |
| Portail | sonde HTTPS | `/api/health` répond `200` avec `"status":"OK"` |
| nginx | nginx-prometheus-exporter | connexions actives, requêtes/s |
| PostgreSQL | postgres-exporter | disponibilité, connexions, taille de la base |
| API Node.js | `prom-client` | requêtes par route et code HTTP, latence (histogramme), état de la base |

---

## 1. Agents node_exporter (sur chaque VM)

### 1.1 Installation

```bash
sudo apt update
sudo apt install -y --no-install-recommends prometheus-node-exporter
```

### 1.2 Restriction d'accès

Les métriques ne doivent être lisibles que par le serveur de supervision. Le filtrage est fait par **systemd** (cgroup BPF), ce qui protège aussi les VMs qui n'ont pas de pare-feu local (LAN). Fichier `/etc/systemd/system/prometheus-node-exporter.service.d/access.conf` :

```ini
[Service]
IPAddressDeny=any
IPAddressAllow=localhost
IPAddressAllow=192.168.99.20
```

```bash
sudo systemctl daemon-reload
sudo systemctl restart prometheus-node-exporter

# Vérification locale
curl -s http://127.0.0.1:9100/metrics | grep node_boot_time_seconds
```

---

## 2. Ouverture des flux sur la passerelle (Rappel Pilier 1)

La politique par défaut du pare-feu est `drop`. Les règles suivantes sont ajoutées à `/etc/nftables.conf` (déjà intégrées dans `configurations_P1/nftables.conf`) : seule la VM monitoring est autorisée, et uniquement vers les ports nécessaires.

```nftables
define MONITORING = 192.168.99.20

# chaîne input : node_exporter de la passerelle
iifname $IF_MGMT ip saddr $MONITORING tcp dport 9100 accept

# chaîne forward : ping, agents et sondes vers le LAN et la DMZ
iifname $IF_MGMT ip saddr $MONITORING oifname { $IF_LAN, $IF_DMZ } icmp type echo-request accept
iifname $IF_MGMT ip saddr $MONITORING oifname $IF_LAN tcp dport { 53, 445, 631, 636, 9100 } accept
iifname $IF_MGMT ip saddr $MONITORING oifname $IF_LAN udp dport 53 accept
iifname $IF_MGMT ip saddr $MONITORING oifname $IF_DMZ ip daddr 192.168.10.20 tcp dport { 443, 9100, 9113, 9187, 9300 } accept
```

```bash
sudo nft -c -f /etc/nftables.conf && sudo nft -f /etc/nftables.conf
```

L'enregistrement DNS `monitoring IN A 192.168.99.20` est ajouté à la zone `edutech.local` (numéro de série incrémenté).

---

## 3. Métriques du portail (VM web)

Le `docker-compose.yml` principal ajoute deux exporteurs et un port dédié aux métriques de l'API :

* **nginx-exporter** lit `stub_status` sur un port interne (`8081`, non publié, réservé aux réseaux Docker)
* **postgres-exporter** se connecte à la base `portail` par le réseau interne `backend-network`
* **API** : la route `/metrics` (bibliothèque `prom-client`) est publiée par nginx sur le port `9300` uniquement ; elle **n'est pas accessible** par le site public (`https://…/metrics` renvoie 404)

Les ports de métriques sont publiés sur l'adresse définie par `METRICS_BIND` (par défaut `127.0.0.1`). Sur la VM web, ajoutez dans `.env` :

```bash
METRICS_BIND=192.168.10.20
```

Vérification :

```bash
curl -s http://192.168.10.20:9300/metrics | grep http_requests_total
curl -s http://192.168.10.20:9113/metrics | grep nginx_up
curl -s http://192.168.10.20:9187/metrics | grep '^pg_up'
```

---

## 4. Serveur de supervision (VM monitoring)

### 4.1 Docker

Installation de Docker Engine et du plugin Compose depuis le dépôt officiel (`scripts_P5/02-install-docker.sh`).

### 4.2 Configuration

| Fichier | Rôle |
|---|---|
| `monitoring/prometheus/prometheus.yml` | cibles (7 VMs, 3 exporteurs du portail, 6 types de sondes), lien vers Alertmanager |
| `monitoring/prometheus/alert_rules.yml` | 14 règles d'alerte |
| `monitoring/blackbox/blackbox.yml` | modules de sondes (ICMP, DNS, SSH, TLS, TCP, HTTPS) |
| `monitoring/alertmanager/alertmanager.yml` | regroupement, répétition, inhibition, destinataires |
| `monitoring/grafana/provisioning/` | source de données et tableau de bord chargés automatiquement |
| `monitoring/grafana/dashboards/edutech-infrastructure.json` | tableau de bord « EduTech - Supervision de l'infrastructure » |

### 4.3 Démarrage

```bash
cd monitoring
cp .env.example .env        # définir GRAFANA_ADMIN_PASSWORD
chmod 600 .env
docker compose up -d
```

Contrôle de la configuration :

```bash
docker compose exec prometheus promtool check config /etc/prometheus/prometheus.yml
docker compose exec alertmanager amtool check-config /etc/alertmanager/alertmanager.yml
```

### 4.4 Accès aux interfaces

Les interfaces ne sont joignables que depuis le réseau de gestion. Depuis le poste administrateur, passez par le bastion avec un tunnel SSH :

```bash
ssh -p 2222 -L 3000:192.168.99.20:3000 -L 9090:192.168.99.20:9090 -L 9093:192.168.99.20:9093 admin_user@<IP_WAN_passerelle>
```

Puis ouvrez `http://localhost:3000` (Grafana), `http://localhost:9090/targets` (Prometheus) et `http://localhost:9093` (Alertmanager).

---

## 5. Règles d'alerte

| Alerte | Condition | Délai | Gravité |
|---|---|---|---|
| `InstanceDown` | cible node/nginx/postgres/api injoignable | 2 min | critical |
| `ServiceDown` | une sonde de service échoue | 2 min | critical |
| `HostUnreachable` | ping échoué | 2 min | critical |
| `CertificateExpiringSoon` | certificat TLS expire dans < 14 jours | 1 h | warning |
| `HighCpuUsage` | CPU > 90 % | 10 min | warning |
| `HighMemoryUsage` | RAM > 90 % | 5 min | warning |
| `LowDiskSpace` | espace libre < 15 % | 5 min | critical |
| `HostRebooted` | démarrage depuis < 10 min | — | info |
| `NginxDown` | `nginx_up == 0` | 1 min | critical |
| `PostgresDown` | `pg_up == 0` | 1 min | critical |
| `PostgresTooManyConnections` | connexions > 80 % du maximum | 5 min | warning |
| `ApiHighErrorRate` | réponses 5xx > 5 % | 5 min | warning |
| `ApiSlowResponses` | latence p95 > 1 s | 5 min | warning |
| `ApiDatabaseErrors` | l'API ne peut plus lire la base | 2 min | critical |

**Alertmanager** regroupe les alertes par nom et par instance, les répète toutes les 4 h (1 h pour les critiques) et masque une alerte `warning` quand une alerte `critical` concerne la même instance. Pour recevoir des courriels, complétez le bloc `email_configs` de `alertmanager.yml`.

---

## 6. Tests de validation

```bash
# 1. Toutes les cibles doivent être "up"
curl -s http://192.168.99.20:9090/api/v1/targets | python3 -m json.tool | grep '"health"'

# 2. Simuler une panne : arrêter Samba sur files (192.168.20.10)
sudo systemctl stop smbd
#    -> après ~2 min : alerte ServiceDown (service=samba) dans Alertmanager et Grafana
sudo systemctl start smbd
#    -> l'alerte se résout automatiquement

# 3. Vérifier que les métriques sont protégées (depuis un client du LAN, ex. 192.168.20.100)
curl -m 5 http://192.168.20.2:9100/metrics    # doit échouer (refusé par systemd)
```
