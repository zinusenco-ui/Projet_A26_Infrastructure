# Pilier 1 : Socle Réseau, Filtrage et Sécurité Périmétrique

Ce document regroupe l'ensemble des commandes et des fichiers de configuration nécessaires au déploiement de l'infrastructure réseau de base sous **Debian 12 / Ubuntu Server (22.04/24.04)** en utilisant un plan d'adressage privé basé sur **192.168.0.0/16** découpé en sous-réseaux `/24`.

## Plan d'adressage IP de référence (Sous-réseaux `192.168.x.0/24`)

Pour la cohérence des configurations ci-dessous, voici la topologie retenue :

* **WAN (Accès Internet)** : `eth0` (DHCP ou IP publique selon l'hébergeur/routeur FAI)
* **DMZ Publique (`192.168.10.0/24`)** : `eth1` | Passerelle : `192.168.10.1`
* **LAN Interne (`192.168.20.0/24`)** : `eth2` | Passerelle : `192.168.20.1`
* **Réseau de Gestion / Admin (`192.168.99.0/24`)** : `eth3` | Passerelle : `192.168.99.1`

**Serveurs clés :**

* **Passerelle / Pare-feu** : `.1` sur chaque sous-réseau (`192.168.10.1`, `192.168.20.1`, `192.168.99.1`)
* **Bastion SSH** : `192.168.99.10` (Interface Admin)
* **Serveur Web (DMZ)** : `192.168.10.20`
* **Serveur DNS & DHCP** : `192.168.20.2`

---

## 1. Segmentation et Routage (Passerelle Linux)

### 1.1 Activation du routage IP (IP Forwarding)

Sur la machine faisant office de routeur/pare-feu principal :

```bash
# Activer le routage IPv4 de manière permanente dans sysctl
sudo sed -i 's/#net.ipv4.ip_forward=1/net.ipv4.ip_forward=1/' /etc/sysctl.conf

# Appliquer immédiatement la modification
sudo sysctl -p
```

### 1.2 Configuration réseau statique (Netplan - Ubuntu / Debian récent)

Éditez le fichier `/etc/netplan/00-installer-config.yaml` :

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    # Interface WAN (vers Internet)
    eth0:
      dhcp4: true
    # Interface DMZ Publique
    eth1:
      addresses:
        - 192.168.10.1/24
    # Interface LAN Interne
    eth2:
      addresses:
        - 192.168.20.1/24
    # Interface Réseau de Gestion (Management)
    eth3:
      addresses:
        - 192.168.99.1/24
```

Appliquez la configuration :

```bash
sudo chmod 600 /etc/netplan/00-installer-config.yaml
sudo netplan apply
```

*(Note : Si vous utilisez `/etc/network/interfaces` sous Debian standard, déclarez chaque interface avec `iface ethX inet static` suivi de `address 192.168.X.1` et `netmask 255.255.255.0`.)*

---

## 2. Sécurité Périmétrique (Pare-feu `nftables`)

`nftables` permet de gérer finement le filtrage inter-réseaux (Forwarding) et la traduction d'adresses (NAT).

### 2.1 Installation et activation

```bash
sudo apt update && sudo apt install -y nftables
sudo systemctl enable --now nftables
```

### 2.2 Configuration des règles (`/etc/nftables.conf`)

Remplacez le contenu de `/etc/nftables.conf` par la politique stricte suivante (fermeture de tous les flux par défaut) :

```nftables
#!/usr/sbin/nft -f

# Réinitialiser toutes les règles existantes
flush ruleset

# Définition des variables d'interfaces et de sous-réseaux
define IF_WAN = "eth0"
define IF_DMZ = "eth1"
define IF_LAN = "eth2"
define IF_MGMT = "eth3"

define NET_DMZ = 192.168.10.0/24
define NET_LAN = 192.168.20.0/24
define NET_MGMT = 192.168.99.0/24

# Pilier 5 : serveur de supervision (Prometheus)
define MONITORING = 192.168.99.20

table inet filter {
    # Chaîne INPUT : Trafic destiné directement au pare-feu
    chain input {
        type filter hook input priority 0; policy drop;

        # Autoriser le trafic local (loopback)
        iif "lo" accept

        # Autoriser les connexions déjà établies ou liées
        ct state established,related accept
        ct state invalid drop

        # Autoriser le ping (ICMP) uniquement depuis le LAN et le réseau de gestion
        iifname { $IF_LAN, $IF_MGMT } ip protocol icmp accept

        # Autoriser DNS et DHCP depuis le LAN vers la passerelle si nécessaire
        iifname $IF_LAN udp dport { 53, 67 } accept
        iifname $IF_LAN tcp dport 53 accept

        # Autoriser l'administration SSH du pare-feu UNIQUEMENT depuis le réseau de gestion
        iifname $IF_MGMT tcp dport 22 accept

        # Pilier 5 : node_exporter de la passerelle, lu uniquement par la VM monitoring
        iifname $IF_MGMT ip saddr $MONITORING tcp dport 9100 accept
    }

    # Chaîne FORWARD : Trafic qui traverse le pare-feu d'une zone à une autre
    chain forward {
        type filter hook forward priority 0; policy drop;

        # Maintenir les connexions déjà établies
        ct state established,related accept
        ct state invalid drop

        # 1. Accès Internet (Sortie vers WAN pour tous les sous-réseaux internes)
        iifname { $IF_LAN, $IF_DMZ, $IF_MGMT } oifname $IF_WAN accept

        # 2. Flux vers la DMZ (ex: HTTP/HTTPS depuis Internet et le LAN)
        oifname $IF_DMZ tcp dport { 80, 443 } accept

        # 3. Flux depuis le LAN vers le serveur DNS/DHCP interne (192.168.20.2)
        iifname $IF_LAN ip daddr 192.168.20.2 udp dport { 53, 67 } accept
        iifname $IF_LAN ip daddr 192.168.20.2 tcp dport 53 accept

        # 4. Flux de gestion : Le réseau MGMT peut administrer le LAN et la DMZ en SSH
        iifname $IF_MGMT oifname { $IF_LAN, $IF_DMZ } tcp dport 22 accept

        # 5. Accès au Bastion SSH depuis le WAN ou le LAN (port SSH personnalisé 2222)
        oifname $IF_MGMT ip daddr 192.168.99.10 tcp dport 2222 accept

        # 6. Pilier 5 : supervision depuis la VM monitoring (voir pilier5.md)
        iifname $IF_MGMT ip saddr $MONITORING oifname { $IF_LAN, $IF_DMZ } icmp type echo-request accept
        iifname $IF_MGMT ip saddr $MONITORING oifname $IF_LAN tcp dport { 53, 445, 631, 636, 9100 } accept
        iifname $IF_MGMT ip saddr $MONITORING oifname $IF_LAN udp dport 53 accept
        iifname $IF_MGMT ip saddr $MONITORING oifname $IF_DMZ ip daddr 192.168.10.20 tcp dport { 443, 9100, 9113, 9187, 9300 } accept
    }

    # Chaîne OUTPUT : Trafic sortant initié par le pare-feu lui-même
    chain output {
        type filter hook output priority 0; policy accept;
    }
}

# Table NAT pour la traduction d'adresses (Accès Internet et Redirection de ports)
table ip nat {
    chain prerouting {
        type nat hook prerouting priority -100;

        # Rediriger le trafic Web entrant (WAN) vers le serveur Web en DMZ (192.168.10.20)
        iifname $IF_WAN tcp dport { 80, 443 } dnat to 192.168.10.20

        # Rediriger le port 2222 entrant vers le Bastion SSH (192.168.99.10)
        iifname $IF_WAN tcp dport 2222 dnat to 192.168.99.10:2222
    }

    chain postrouting {
        type nat hook postrouting priority 100;

        # Masquerade (NAT dynamique) pour permettre aux sous-réseaux 192.168.x.0/24 d'accéder à Internet
        oifname $IF_WAN ip saddr { $NET_DMZ, $NET_LAN, $NET_MGMT } masquerade
    }
}
```

Appliquez et vérifiez les règles :

```bash
# Charger le fichier de configuration
sudo nft -f /etc/nftables.conf

# Vérifier les règles actives
sudo nft list ruleset
```

---

## 3. Accès Distant Durci (Bastion SSH + Fail2ban)

À exécuter sur le serveur **Bastion SSH** (`192.168.99.10`) et à décliner sur l'ensemble des serveurs de l'infrastructure.

### 3.1 Génération des clés Ed25519 (Sur le poste client administrateur)

```bash
# Générer une paire de clés cryptographiques Ed25519 avec commentaire
ssh-keygen -t ed25519 -C "admin@edutech.local"

# Copier la clé publique vers le serveur Bastion (avant désactivation du mot de passe)
ssh-copy-id -i ~/.ssh/id_ed25519.pub admin_user@192.168.99.10
```

### 3.2 Durcissement du démon SSH (`/etc/ssh/sshd_config`)

Créez un fichier dédié `/etc/ssh/sshd_config.d/99-hardening.conf` pour surcharger proprement la configuration par défaut :

```ssh-config
# Changer le port par défaut pour réduire le bruit des scans automatisés
Port 2222

# Désactiver complètement l'accès direct en tant que root
PermitRootLogin no

# Activer uniquement l'authentification par clé publique
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys

# Désactiver toutes les formes d'authentification par mot de passe
PasswordAuthentication no
PermitEmptyPasswords no
ChallengeResponseAuthentication no
KbdInteractiveAuthentication no
UsePAM yes

# Restreindre l'accès aux utilisateurs autorisés uniquement
AllowUsers admin_user

# Désactiver les fonctionnalités inutiles et potentiellement risquées
X11Forwarding no
AllowTcpForwarding yes
AllowAgentForwarding no
MaxAuthTries 3
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
```

Testez et redémarrez le service SSH :

```bash
# Vérifier la syntaxe de la configuration avant redémarrage (CRITIQUE)
sudo sshd -t

# Redémarrer le service SSH
sudo systemctl restart ssh
```

### 3.3 Installation et configuration de Fail2ban

```bash
# Installer Fail2ban
sudo apt update && sudo apt install -y fail2ban
```

Créez le fichier `/etc/fail2ban/jail.local` :

```ini
[DEFAULT]
# Durée du bannissement (1 heure)
bantime = 3600
# Fenêtre de temps d'observation des échecs (10 minutes)
findtime = 600
# Nombre maximal de tentatives échouées avant bannissement
maxretry = 3
# Utiliser nftables comme backend de blocage
banaction = nftables-multiport
# Ne jamais bannir les adresses locales ou le réseau d'administration interne
ignoreip = 127.0.0.1/8 ::1 192.168.99.0/24

[sshd]
enabled = true
port = 2222
filter = sshd
backend = systemd
maxretry = 3
```

Activez et vérifiez Fail2ban :

```bash
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
```

---

## 4. Services d'Infrastructure (DNS BIND9 & DHCP)

À déployer sur le serveur d'infrastructure interne (`192.168.20.2`).

### 4.1 Serveur DNS interne faisant autorité (`BIND9`)

#### Installation

```bash
sudo apt update && sudo apt install -y bind9 bind9utils bind9-doc
```

#### Configuration globale (`/etc/bind/named.conf.options`)

```bind
options {
    directory "/var/cache/bind";

    // Autoriser les requêtes uniquement depuis nos sous-réseaux internes
    acl "reseaux_internes" {
        127.0.0.0/8;
        192.168.10.0/24; // DMZ
        192.168.20.0/24; // LAN
        192.168.99.0/24; // MGMT
    };

    allow-query { reseaux_internes; };
    allow-recursion { reseaux_internes; };

    // Transférer les requêtes externes (Internet) vers des DNS publics sécurisés
    forwarders {
        9.9.9.9;
        1.1.1.1;
    };

    dnssec-validation auto;
    listen-on { 127.0.0.1; 192.168.20.2; };
    listen-on-v6 { none; };
};
```

#### Déclaration des zones (`/etc/bind/named.conf.local`)

```bind
// Zone directe pour le domaine edutech.local
zone "edutech.local" {
    type master;
    file "/etc/bind/zones/db.edutech.local";
};

// Zone inverse pour le réseau LAN (192.168.20.0/24)
zone "20.168.192.in-addr.arpa" {
    type master;
    file "/etc/bind/zones/db.192.168.20";
};
```

#### Création des fichiers de zone

```bash
sudo mkdir -p /etc/bind/zones
```

**1. Fichier de zone directe (`/etc/bind/zones/db.edutech.local`) :**

```bind
$TTL    604800
@       IN      SOA     ns1.edutech.local. admin.edutech.local. (
                              2026120402 ; Serial (YYYYMMDDXX)
                         604800         ; Refresh
                          86400         ; Retry
                        2419200         ; Expire
                         604800 )       ; Negative Cache TTL
;
; Serveur de noms
@       IN      NS      ns1.edutech.local.

; Enregistrements A (Infrastructure & Serveurs)
ns1         IN      A       192.168.20.2
gw-lan      IN      A       192.168.20.1
gw-dmz      IN      A       192.168.10.1
gw-mgmt     IN      A       192.168.99.1
bastion     IN      A       192.168.99.10
monitoring  IN      A       192.168.99.20
web         IN      A       192.168.10.20

; Pilier 2 : annuaire et serveur de fichiers/impression
ldap        IN      A       192.168.20.3
files       IN      A       192.168.20.10

; Alias (CNAME)
dns         IN      CNAME   ns1.edutech.local.
dhcp        IN      CNAME   ns1.edutech.local.
```

**2. Fichier de zone inverse (`/etc/bind/zones/db.192.168.20`) :**

```bind
$TTL    604800
@       IN      SOA     ns1.edutech.local. admin.edutech.local. (
                              2026120401 ; Serial
                         604800         ; Refresh
                          86400         ; Retry
                        2419200         ; Expire
                         604800 )       ; Negative Cache TTL
;
@       IN      NS      ns1.edutech.local.

; Enregistrements PTR (Résolution inverse IP -> Nom)
1       IN      PTR     gw-lan.edutech.local.
2       IN      PTR     ns1.edutech.local.
3       IN      PTR     ldap.edutech.local.
10      IN      PTR     files.edutech.local.
```

#### Validation et démarrage de BIND9

```bash
# Vérifier la syntaxe des fichiers de configuration et de zones
sudo named-checkconf
sudo named-checkzone edutech.local /etc/bind/zones/db.edutech.local
sudo named-checkzone 20.168.192.in-addr.arpa /etc/bind/zones/db.192.168.20

# Redémarrer BIND9
sudo systemctl restart bind9

# Tester la résolution DNS
dig @192.168.20.2 bastion.edutech.local +short
```

### 4.2 Serveur DHCP (`isc-dhcp-server`)

#### Installation

```bash
sudo apt update && sudo apt install -y isc-dhcp-server
```

#### Sélection de l'interface d'écoute (`/etc/default/isc-dhcp-server`)

```bash
# Définir l'interface réseau sur laquelle le serveur DHCP distribue les adresses
sudo sed -i 's/INTERFACESv4=""/INTERFACESv4="eth0"/' /etc/default/isc-dhcp-server
```

*(Remplacez `eth0` par le nom exact de l'interface du serveur DNS/DHCP connectée au LAN `192.168.20.0/24`.)*

#### Configuration des plages et réservations (`/etc/dhcp/dhcpd.conf`)

Remplacez le contenu de `/etc/dhcp/dhcpd.conf` par :

```dhcp
# Options globales du domaine
option domain-name "edutech.local";
option domain-name-servers 192.168.20.2;

# Durée des baux (en secondes)
default-lease-time 3600;
max-lease-time 7200;

# Déclarer ce serveur comme serveur DHCP officiel du réseau
authoritative;

# Configuration du sous-réseau LAN Interne (192.168.20.0/24)
subnet 192.168.20.0 netmask 255.255.255.0 {
    # Plage d'attribution dynamique pour les postes clients
    range 192.168.20.100 192.168.20.200;
    
    # Passerelle par défaut distribuée aux clients
    option routers 192.168.20.1;
    option broadcast-address 192.168.20.255;
}

# ==========================================================
# RÉSERVATIONS STATIQUES (Basées sur l'adresse MAC)
# ==========================================================

host serveur-dns-dhcp {
    hardware ethernet 08:00:27:20:00:02;
    fixed-address 192.168.20.2;
}

host serveur-ldap {
    hardware ethernet 08:00:27:20:00:03;
    fixed-address 192.168.20.3;
}

host serveur-fichiers-lan {
    hardware ethernet 08:00:27:20:00:10;
    fixed-address 192.168.20.10;
}
```

#### Validation et démarrage du service DHCP

```bash
# Tester la validité de la syntaxe du fichier dhcpd.conf
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf

# Activer et redémarrer le serveur DHCP
sudo systemctl enable --now isc-dhcp-server
sudo systemctl restart isc-dhcp-server
```